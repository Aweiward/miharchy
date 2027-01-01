package miharchy.core

import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.SMangaUpdate
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import kotlinx.serialization.json.double
import java.nio.file.Files
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

object DownloadSite {
    @Volatile var base = ""
    /** Chapters the source lists above its own, newest first: a test's new chapters. */
    @Volatile var extra = emptyList<Pair<String, String>>()
}

/** Chapter /c/ok has two pages, /c/empty none, and /c/html an error page where its second page should be; /c/long has twelve, on a path of the source's own. */
open class FixtureDownloads : HttpSource() {
    override val name = "Fixture Downloads"
    override val lang = "en"
    override val supportsLatest = false
    override val baseUrl get() = DownloadSite.base

    override suspend fun getPopularManga(page: Int) = MangasPage(listOf(SManga.create().apply { url = "/m/1"; title = "Manga: 1/2" }), false)
    override suspend fun getLatestUpdates(page: Int) = getPopularManga(page)
    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList) = getPopularManga(page)
    override suspend fun getMangaUpdate(manga: SManga, chapters: List<SChapter>, needsDetails: Boolean, needsChapters: Boolean): SMangaUpdate {
        val details = SManga.create().apply { url = manga.url; title = manga.title; initialized = true }
        val list = DownloadSite.extra + listOf("/c/ok" to "Chapter 1", "/c/twin" to "Chapter 1", "/c/empty" to "Chapter 2", "/c/html" to "Chapter 3")
        return SMangaUpdate(details, list.map { (u, n) -> SChapter.create().apply { url = u; name = n; date_upload = 1_700_000_000_000 } })
    }
    override suspend fun getPageList(chapter: SChapter) = when (chapter.url) {
        "/c/empty" -> emptyList()
        "/c/html" -> listOf(Page(0, "", "$baseUrl/p0.png"), Page(1, "", "$baseUrl/error.html"))
        "/c/long" -> List(12) { Page(it, "", "$baseUrl/v$versionId/$it.png") }
        else -> listOf(Page(0, "", "$baseUrl/p0.png"), Page(1, "", "$baseUrl/p1.png"))
    }
    override fun getMangaUrl(manga: SManga) = baseUrl + manga.url
    override fun getChapterUrl(chapter: SChapter) = baseUrl + chapter.url
}

/** Another source with the same name, manga and chapters, so its files want the same names too. */
class TwinDownloads : FixtureDownloads() {
    override val versionId = 2
}

class DownloadsTest {
    private val work = Files.createTempDirectory("downloads")
    private val png = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 9, 9)

    private fun ids(vararg ids: Long) = buildJsonObject { put("ids", JsonArray(ids.map(::JsonPrimitive))) }
    private fun JsonObject.queue() = this["queue"]!!.jsonArray.map { it.jsonObject }
    private fun JsonObject.chapterId() = this["chapter"]!!.jsonObject["id"]!!.jsonPrimitive.long

    /** Waits on the downloads topic until the downloader has nothing left to try. */
    private suspend fun Downloads.idle(): JsonObject = withTimeout(30_000) {
        status.first { s -> s is JsonObject && s["state"]!!.jsonPrimitive.content == "STOPPED" && s.queue().none { it["state"]!!.jsonPrimitive.content != "ERROR" } }.jsonObject
    }

    @Test
    fun theQueueDownloadsKeepsReasonsAndReadsOffline() = runBlocking {
        val requests = mutableListOf<String>()
        // Set, it holds every second page, so a download waits half done.
        val hold = AtomicReference<CountDownLatch?>(null)
        Site { ex ->
            synchronized(requests) { requests += ex.requestURI.path }
            when (ex.requestURI.path) {
                "/p0.png" -> png
                "/p1.png" -> png.also { hold.get()?.await(20, TimeUnit.SECONDS) }
                "/error.html" -> "<html>blocked</html>".toByteArray()
                else -> null
            }
        }.use { site ->
            DownloadSite.base = site.url
            TestRepo(work, "eu.kanade.tachiyomi.extension.en.fixturedownloads").use { repo ->
                val (ks, key) = repo.keystore("downloads")
                repo.publish(key, 1, repo.jar(listOf(FixtureDownloads::class.java), ks))
                Database(work.resolve("core.db")).use { db ->
                    val extensions = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
                    extensions.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                    extensions.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
                    val root = work.resolve("downloads")
                    val folder = DownloadsFolder(root)
                    val browse = Browse(db, TestHost.host, extensions, work.resolve("covers"), folder)
                    val sid = browse.routes.call("source.list")["sources"]!!.jsonArray.last().jsonObject["id"]!!.jsonPrimitive.content
                    val mangaId = browse.routes.call("source.popular", buildJsonObject { put("source", sid); put("page", 1) })["mangas"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
                    val chapters = browse.routes.call("manga.refresh", buildJsonObject { put("id", mangaId) })["chapters"]!!.jsonArray.map { it.jsonObject }
                    fun chapter(url: String) = chapters.single { it["url"]!!.jsonPrimitive.content == url }["id"]!!.jsonPrimitive.long
                    val (ok, twin, empty, html) = listOf("/c/ok", "/c/twin", "/c/empty", "/c/html").map(::chapter)

                    var downloads = Downloads(db, browse, extensions, folder)
                    assertEquals("STOPPED", downloads.routes.call("download.queue")["state"]!!.jsonPrimitive.content)
                    val started = downloads.routes.call("download.enqueue", ids(ok, twin, empty, html))
                    assertEquals("STARTED", started["state"]!!.jsonPrimitive.content)
                    assertEquals(listOf(ok, twin, empty, html), started.queue().map { it.chapterId() })

                    // A failed chapter keeps its reason and does not stop the next one.
                    val after = downloads.idle()
                    assertEquals(listOf(empty, html), after.queue().map { it.chapterId() })
                    val reasons = after.queue().map { it["error"]!!.jsonObject["message"]!!.jsonPrimitive.content to it["tries"].toString() }
                    assertEquals("Chapter does not have any pages to download" to "1", reasons[0])
                    assertTrue(reasons[1].first.startsWith("Page 2 of Fixture Downloads (EN) is not an image"), reasons[1].first)

                    // Mihon's names: the title's ':' and '/' become '_', and the second "Chapter 1" gets the url hash.
                    val dir = root.resolve("Fixture Downloads (EN)/Manga_ 1_2")
                    assertEquals(listOf("Chapter 1.cbz", "Chapter 1_" + md5("/c/twin").take(6) + ".cbz"), Files.list(dir).use { s -> s.map { it.fileName.toString() }.sorted().toList() })
                    assertEquals(listOf("001.png", "002.png"), cbzPages(dir.resolve("Chapter 1.cbz")))
                    val rows = browse.routes.call("chapter.list", ids(ok, empty))["chapters"]!!.jsonArray.map { it.jsonObject["isDownloaded"].toString() }
                    assertEquals(listOf("true", "false"), rows)
                    val library = Library(db, extensions).routes
                    library.call("manga.update", buildJsonObject { put("ids", JsonArray(listOf(JsonPrimitive(mangaId)))); put("inLibrary", true) })
                    assertEquals("2", library.call("library.list")["mangas"]!!.jsonArray.single().jsonObject["downloadCount"].toString())

                    // A retry goes back in line where it is and keeps its tries.
                    downloads.routes.call("download.enqueue", ids(empty))
                    assertEquals("2", downloads.idle().queue().first { it.chapterId() == empty }["tries"].toString())

                    // The order survives a restart, stopped.
                    downloads.routes.call("download.reorder", buildJsonObject { put("chapterId", html); put("to", 0) })
                    // A whole order skips ids that left the queue and keeps the ones it leaves out.
                    val whole = downloads.routes.call("download.reorder", buildJsonObject { put("order", JsonArray(listOf(ok, empty).map(::JsonPrimitive))) })
                    assertEquals(listOf(empty, html), whole.queue().map { it.chapterId() })
                    downloads.routes.call("download.reorder", buildJsonObject { put("order", JsonArray(listOf(JsonPrimitive(html)))) })
                    downloads = Downloads(db, browse, extensions, folder)
                    val restarted = downloads.routes.call("download.queue")
                    assertEquals("STOPPED", restarted["state"]!!.jsonPrimitive.content)
                    assertEquals(listOf(html, empty), restarted.queue().map { it.chapterId() })

                    // The reader reads a downloaded chapter with no network: a new Browse has no page list cached.
                    val before = synchronized(requests) { requests.size }
                    val offline = Browse(db, TestHost.host, extensions, work.resolve("covers"), folder)
                    assertEquals(2, offline.routes.call("chapter.pages", buildJsonObject { put("id", ok) })["pages"]!!.jsonArray.size)
                    assertTrue(offline.images.getValue("page")(listOf(ok.toString(), "1")).bytes.contentEquals(png))
                    assertEquals(before, synchronized(requests) { requests.size }, "no request reached the site")

                    // Delete takes the file and the flag.
                    val deletedReply = downloads.routes.call("download.delete", ids(ok))
                    assertEquals(listOf(html, empty), deletedReply.queue().map { it.chapterId() }, "the reply carries the status")
                    val deleted = deletedReply["chapters"]!!.jsonArray.single().jsonObject
                    assertEquals("false", deleted["isDownloaded"].toString())
                    assertTrue(!Files.exists(dir.resolve("Chapter 1.cbz")))

                    // Stop and dequeue cancel a running download: no .part and no .cbz stay.
                    fun parts() = Files.walk(root).use { s -> s.filter { it.toString().endsWith(".part") }.count() }
                    suspend fun halfDone() = withTimeout(20_000) {
                        downloads.status.first { s -> s is JsonObject && s.queue().any { it.chapterId() == ok && it["progress"]!!.jsonPrimitive.double == 0.5 } }
                    }
                    for (cancel in listOf("download.stop", "download.dequeue")) {
                        val latch = CountDownLatch(1).also(hold::set)
                        downloads.routes.call("download.enqueue", ids(ok))
                        halfDone()
                        val after = downloads.routes.call(cancel, ids(ok))
                        latch.countDown()
                        assertEquals(if (cancel == "download.stop") listOf("QUEUED") else emptyList(), after.queue().filter { it.chapterId() == ok }.map { it["state"]!!.jsonPrimitive.content }, cancel)
                        assertEquals(0L, parts(), cancel)
                        assertTrue(!Files.exists(dir.resolve("Chapter 1.cbz")), cancel)
                    }
                    hold.set(null)

                    // Enqueues that land as the worker stops never leave a queue that says STARTED and waits.
                    repeat(300) { downloads.routes.call("download.enqueue", ids(empty)) }
                    assertEquals("STOPPED", downloads.idle()["state"]!!.jsonPrimitive.content)
                    assertEquals(0, downloads.routes.call("download.clear").queue().size)
                    downloads.routes.expect(Kind.notFound, "download.enqueue", ids(999))
                    downloads.routes.expect(Kind.notFound, "download.reorder", buildJsonObject { put("chapterId", ok); put("to", 0) })
                }
            }
        }
    }

    @Test
    fun sourcesDownloadAtOnceAndPagesLandInOrder() = runBlocking {
        // Requests on their way per source, the most there were at once, and the most of both sources together.
        val now = mutableMapOf("v1" to 0, "v2" to 0)
        val most = mutableMapOf("v1" to 0, "v2" to 0, "all" to 0)
        val hold = AtomicReference<CountDownLatch?>(null)
        // With this set, [hold] holds the first page only: the pages after it arrive and wait for it.
        val firstOnly = java.util.concurrent.atomic.AtomicBoolean()
        fun page(source: String, index: Int) = png + source.last().code.toByte() + index.toByte()
        Site { ex ->
            val part = ex.requestURI.path.trim('/').split('/')
            if (part.size == 1) return@Site if (part[0].endsWith(".png")) png else null
            val index = part[1].removeSuffix(".png").toInt()
            synchronized(now) {
                now[part[0]] = now.getValue(part[0]) + 1
                most[part[0]] = maxOf(most.getValue(part[0]), now.getValue(part[0]))
                most["all"] = maxOf(most.getValue("all"), now.values.sum())
            }
            if (index == 0 || !firstOnly.get()) hold.get()?.await(20, TimeUnit.SECONDS)
            // The first of each three answers last, so the pages arrive out of order.
            Thread.sleep(if (index % 3 == 0) 90 else 30)
            synchronized(now) { now[part[0]] = now.getValue(part[0]) - 1 }
            page(part[0], index)
        }.use { site ->
            DownloadSite.base = site.url
            DownloadSite.extra = listOf("/c/long" to "Long")
            TestRepo(work, "eu.kanade.tachiyomi.extension.en.fixturedownloads").use { repo ->
                val (ks, key) = repo.keystore("downloads")
                repo.publish(key, 1, repo.jar(listOf(FixtureDownloads::class.java, TwinDownloads::class.java), ks))
                Database(work.resolve("core.db")).use { db ->
                    val extensions = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
                    extensions.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                    extensions.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
                    val root = work.resolve("downloads")
                    val folder = DownloadsFolder(root)
                    val browse = Browse(db, TestHost.host, extensions, work.resolve("covers"), folder)
                    val downloads = Downloads(db, browse, extensions, folder)
                    val r = browse.routes + downloads.routes + Settings(db, work.resolve("covers"), folder, moveDownloads = downloads::moveTo).routes
                    suspend fun set(vararg pairs: Pair<String, JsonPrimitive>) = r.call("settings.set", buildJsonObject { put("settings", JsonObject(pairs.toMap())) })
                    // Each source's chapters by url: the first source is v1's.
                    val chapters = FixtureDownloads().let { listOf(it.id, TwinDownloads().id) }.map { sid ->
                        val manga = r.call("source.popular", buildJsonObject { put("source", sid.toString()); put("page", 1) })["mangas"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
                        r.call("manga.refresh", buildJsonObject { put("id", manga) })["chapters"]!!.jsonArray.associate { it.jsonObject["url"]!!.jsonPrimitive.content to it.jsonObject["id"]!!.jsonPrimitive.long }
                    }
                    val (one, two) = chapters.map { it.getValue("/c/long") }
                    val short = chapters[0].getValue("/c/ok")
                    fun JsonObject.states() = queue().associate { it.chapterId() to it["state"]!!.jsonPrimitive.content }
                    suspend fun downloading(vararg ids: Long) = withTimeout(20_000) {
                        downloads.status.first { s -> s is JsonObject && s.states().filterValues { it == "DOWNLOADING" }.keys == ids.toSet() }.jsonObject
                    }
                    suspend fun pagesAsked(n: Int) = withTimeout(20_000) { while (synchronized(now) { now.values.sum() } < n) kotlinx.coroutines.delay(10) }
                    fun waiting() = TestHost.dir.walk().toList().filter { it.name.startsWith("img") && it.name.endsWith(".bin") }
                    fun leftovers() = Files.walk(root).use { s -> s.filter { it.toString().endsWith(".part") }.count() }

                    try {
                        // Serial at 1 and 1: one request at a time, whatever the source.
                        set("parallelSourceLimit" to JsonPrimitive(1), "parallelPageLimit" to JsonPrimitive(1))
                        r.call("download.enqueue", ids(one, two))
                        assertEquals(emptyList(), downloads.idle().queue())
                        assertEquals(mapOf("v1" to 1, "v2" to 1, "all" to 1), most.toMap())
                        r.call("download.delete", ids(one, two))

                        // Both sources at once, seven pages each, and never two chapters of one source.
                        synchronized(now) { most.keys.toList().forEach { most[it] = 0 } }
                        set("parallelSourceLimit" to JsonPrimitive(5), "parallelPageLimit" to JsonPrimitive(7))
                        val latch = CountDownLatch(1).also(hold::set)
                        r.call("download.enqueue", ids(one, short, two))
                        assertEquals("QUEUED", downloading(one, two).states()[short])
                        pagesAsked(14)
                        latch.countDown()
                        hold.set(null)
                        assertEquals(emptyList(), downloads.idle().queue())
                        assertEquals(mapOf("v1" to 7, "v2" to 7, "all" to 14), most.toMap())
                        // The two "Long" chapters want one name: each has a file, with its own pages in order.
                        val files = db.run { c -> listOf(one, two).map { id -> root.resolve(c.query("SELECT download_path FROM chapter WHERE id = ?", id) { it.getString(1) }.single()) } }
                        assertEquals(2, files.toSet().size)
                        files.zip(listOf("v1", "v2")).forEach { (file, source) ->
                            assertEquals((0 until 12).map { page(source, it).toList() }, (0 until 12).map { cbzPage(file, it)!!.toList() })
                        }
                        r.call("download.delete", ids(one, two, short))

                        // Stop, clear, dequeue and a folder move with pages of both on their way leave no .part, no page and no .cbz.
                        firstOnly.set(true)
                        for (cancel in listOf("download.stop", "download.clear", "download.dequeue", "settings.set")) {
                            val held = CountDownLatch(1).also(hold::set)
                            r.call("download.enqueue", ids(one, two))
                            downloading(one, two)
                            // Six pages of each are here and wait for the first (its file is empty yet), and no eighth is asked for.
                            withTimeout(20_000) { while (waiting().count { it.length() > 0 } < 12) kotlinx.coroutines.delay(10) }
                            kotlinx.coroutines.delay(200)
                            assertEquals(14, waiting().size)
                            if (cancel == "settings.set") set("downloadsPath" to JsonPrimitive(work.resolve("moved").toString())) else r.call(cancel, ids(one, two))
                            assertEquals(0L, leftovers(), cancel)
                            // The host deletes the file of a cancelled request on its own time.
                            withTimeout(5_000) { while (waiting().isNotEmpty()) kotlinx.coroutines.delay(10) }
                            assertTrue(Files.walk(root).use { s -> s.noneMatch { it.toString().endsWith(".cbz") } }, cancel)
                            held.countDown()
                            hold.set(null)
                            if (cancel == "settings.set") withTimeout(20_000) { downloads.status.first { it.jsonObject["move"].let { m -> m is JsonObject && m["state"]!!.jsonPrimitive.content == "done" } } }
                            else r.call("download.clear")
                            withTimeout(20_000) { while (synchronized(now) { now.values.sum() } > 0) kotlinx.coroutines.delay(10) }
                        }
                        firstOnly.set(false)
                        // The move starts the queue again, into the new folder.
                        assertEquals(emptyList(), downloads.idle().queue())
                        assertEquals(2, Files.walk(work.resolve("moved")).use { s -> s.filter { it.toString().endsWith(".cbz") }.count() }.toInt())
                        r.call("download.delete", ids(one, two))

                        // Start now on a paused queue: the chapter goes first and starts, and the queue runs.
                        val held = CountDownLatch(1).also(hold::set)
                        r.call("download.enqueue", ids(one, two))
                        r.call("download.stop")
                        val started = r.call("download.startNow", buildJsonObject { put("chapterId", two) })
                        assertEquals("STARTED", started["state"]!!.jsonPrimitive.content)
                        assertEquals(listOf(two, one), started.queue().map { it.chapterId() })
                        assertEquals(mapOf(two to "DOWNLOADING", one to "DOWNLOADING"), started.states())
                        // With one place, start now takes it, and the chapter that had it waits in line.
                        set("parallelSourceLimit" to JsonPrimitive(1))
                        r.call("download.stop")
                        assertEquals(listOf(two to "DOWNLOADING", one to "QUEUED"), r.call("download.start").states().toList())
                        val taken = r.call("download.startNow", buildJsonObject { put("chapterId", one) })
                        assertEquals(listOf(one to "DOWNLOADING", two to "QUEUED"), taken.states().toList())
                        // Its own source's chapter gives way too; a chapter that is gone, or on disk already (below), is refused.
                        val ahead = chapters[0].getValue("/c/html")
                        assertEquals(listOf(ahead to "DOWNLOADING", one to "QUEUED", two to "QUEUED"), r.call("download.startNow", buildJsonObject { put("chapterId", ahead) }).states().toList())
                        r.expect(Kind.notFound, "download.startNow", buildJsonObject { put("chapterId", 999) })
                        held.countDown()
                        hold.set(null)
                        assertEquals(listOf(ahead), downloads.idle().queue().map { it.chapterId() }, "a failure stops nothing else")
                        r.expect(Kind.notFound, "download.startNow", buildJsonObject { put("chapterId", two) })
                        assertEquals(0L, leftovers())
                        assertEquals(emptyList(), waiting())
                    } finally {
                        hold.getAndSet(null)?.countDown()
                        DownloadSite.extra = emptyList()
                    }
                }
            }
        }
    }

    @Test
    fun failuresAndRefusalsLeaveNoSlotTakenAndNoRowLost() = runBlocking {
        val hold = AtomicReference<CountDownLatch?>(null)
        // A whole image: the page cache keeps no cut one.
        val whole = java.io.ByteArrayOutputStream().also { javax.imageio.ImageIO.write(java.awt.image.BufferedImage(1, 1, java.awt.image.BufferedImage.TYPE_INT_RGB), "png", it) }.toByteArray()
        Site { ex ->
            when (ex.requestURI.path) {
                "/p0.png" -> whole
                "/p1.png" -> png.also { hold.get()?.await(20, TimeUnit.SECONDS) }
                else -> null
            }
        }.use { site ->
            DownloadSite.base = site.url
            TestRepo(work, "eu.kanade.tachiyomi.extension.en.fixturedownloads").use { repo ->
                val (ks, key) = repo.keystore("downloads")
                repo.publish(key, 1, repo.jar(listOf(FixtureDownloads::class.java), ks))
                Database(work.resolve("core.db")).use { db ->
                    val extensions = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
                    extensions.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                    extensions.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
                    val root = work.resolve("downloads")
                    val folder = DownloadsFolder(root)
                    fun browse() = Browse(db, TestHost.host, extensions, work.resolve("covers"), folder)
                    val browse = browse()
                    val downloads = Downloads(db, browse, extensions, folder)
                    val r = browse.routes + downloads.routes
                    val sid = r.call("source.list")["sources"]!!.jsonArray.last().jsonObject["id"]!!.jsonPrimitive.content
                    val mangaId = r.call("source.popular", buildJsonObject { put("source", sid); put("page", 1) })["mangas"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
                    val chapters = r.call("manga.refresh", buildJsonObject { put("id", mangaId) })["chapters"]!!.jsonArray.map { it.jsonObject }
                    val (ok, twin, empty) = listOf("/c/ok", "/c/twin", "/c/empty").map { url -> chapters.single { it["url"]!!.jsonPrimitive.content == url }["id"]!!.jsonPrimitive.long }

                    // The source's page, then the cached one: a cached page's file lies in core's own folder, not the system's.
                    val pages = work.resolve("page-files")
                    browse.images.getValue("page")(listOf(ok.toString(), "0"))
                    val cached = browse.pageFile(ok, 0)
                    assertEquals(pages, cached.toPath().parent)
                    assertTrue(cached.readBytes().contentEquals(whole))
                    // The next start deletes what a crash left there.
                    browse()
                    assertTrue(!cached.exists())

                    // The database refuses to save a failure: the queue stops, and the chapter neither stays DOWNLOADING nor runs again.
                    db.run { c -> c.update("CREATE TRIGGER refuse BEFORE UPDATE OF state ON download_queue WHEN NEW.state = 'ERROR' BEGIN SELECT RAISE(ABORT, 'the disk is full'); END") }
                    r.call("download.enqueue", ids(empty))
                    val stopped = withTimeout(10_000) { downloads.status.first { s -> s is JsonObject && s["state"]!!.jsonPrimitive.content == "STOPPED" && s.queue().isNotEmpty() } }.jsonObject
                    assertEquals(listOf("QUEUED" to "0"), stopped.queue().map { it["state"]!!.jsonPrimitive.content to it["tries"].toString() })
                    db.run { c -> c.update("DROP TRIGGER refuse") }
                    r.call("download.start")
                    assertEquals(listOf("ERROR" to "1"), downloads.idle().queue().map { it["state"]!!.jsonPrimitive.content to it["tries"].toString() }, "a start tries it again")

                    // A delete refused while the folder moves leaves the queue as it is. The database is held, so the move cannot end.
                    val held = CountDownLatch(1)
                    val busy = async(Dispatchers.IO) { db.run { held.await(20, TimeUnit.SECONDS) } }
                    val moving = async(start = CoroutineStart.UNDISPATCHED) { downloads.moveTo(work.resolve("moved").toString()) }
                    val refused = async(start = CoroutineStart.UNDISPATCHED) { r.expect(Kind.invalid, "download.delete", ids(empty)) }
                    held.countDown()
                    listOf(busy, moving, refused).awaitAll()
                    withTimeout(10_000) { downloads.status.first { s -> (s.jsonObject["move"] as? JsonObject)?.get("state")?.jsonPrimitive?.content == "done" } }
                    assertEquals(listOf(empty), r.call("download.queue").queue().map { it.chapterId() })

                    // A file that will not go fails the delete, and the queue runs on: the retried chapter still gets its turn.
                    r.call("download.enqueue", ids(ok))
                    downloads.idle()
                    val file = Files.walk(work.resolve("moved")).use { s -> s.filter { it.toString().endsWith(".cbz") }.toList().single() }
                    Files.delete(file)
                    Files.createDirectories(file.resolve("inner"))
                    val latch = CountDownLatch(1).also(hold::set)
                    r.call("download.enqueue", ids(twin))
                    r.call("download.enqueue", ids(empty))
                    r.call("download.startNow", buildJsonObject { put("chapterId", twin) })
                    assertFailsWith<java.nio.file.DirectoryNotEmptyException> { r.call("download.delete", ids(twin, ok)) }
                    latch.countDown()
                    assertEquals(listOf(empty to "2"), downloads.idle().queue().map { it.chapterId() to it["tries"].toString() })
                }
            }
        }
    }

    @Test
    fun aRefreshThatFindsANewChapterDownloadsIt() = runBlocking {
        Site { ex -> if (ex.requestURI.path.endsWith(".png")) png else null }.use { site ->
            DownloadSite.base = site.url
            TestRepo(work, "eu.kanade.tachiyomi.extension.en.fixturedownloads").use { repo ->
                val (ks, key) = repo.keystore("downloads")
                repo.publish(key, 1, repo.jar(listOf(FixtureDownloads::class.java), ks))
                Database(work.resolve("core.db")).use { db ->
                    val extensions = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
                    extensions.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                    extensions.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
                    val root = work.resolve("downloads")
                    val folder = DownloadsFolder(root)
                    val browse = Browse(db, TestHost.host, extensions, work.resolve("covers"), folder)
                    val downloads = Downloads(db, browse, extensions, folder)
                    browse.autoDownload = downloads::auto
                    Settings(db, work.resolve("covers"), folder).routes.call("settings.set", buildJsonObject {
                        put("settings", buildJsonObject { put("autoDownloadNewChapters", true); put("excludeEntryWithUnreadChapters", false) })
                    })
                    val sid = browse.routes.call("source.list")["sources"]!!.jsonArray.last().jsonObject["id"]!!.jsonPrimitive.content
                    val mangaId = browse.routes.call("source.popular", buildJsonObject { put("source", sid); put("page", 1) })["mangas"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
                    Library(db, extensions).routes.call("manga.update", buildJsonObject { put("ids", JsonArray(listOf(JsonPrimitive(mangaId)))); put("inLibrary", true) })
                    val refresh = buildJsonObject { put("id", mangaId) }
                    browse.routes.call("manga.refresh", refresh)
                    assertEquals(emptyList(), downloads.routes.call("download.queue").queue(), "a first fetch downloads nothing")
                    try {
                        DownloadSite.extra = listOf("/c/new" to "Chapter 4")
                        val fresh = browse.routes.call("manga.refresh", refresh)["chapters"]!!.jsonArray.map { it.jsonObject }
                        val new = fresh.single { it["url"]!!.jsonPrimitive.content == "/c/new" }["id"]!!.jsonPrimitive.long
                        downloads.idle()
                        val row = browse.routes.call("chapter.list", ids(new))["chapters"]!!.jsonArray.single().jsonObject
                        assertEquals("true", row["isDownloaded"].toString(), "the new chapter downloaded on its own")
                        assertEquals(listOf("Chapter 4.cbz"), Files.list(root.resolve("Fixture Downloads (EN)/Manga_ 1_2")).use { s -> s.map { it.fileName.toString() }.toList() })
                    } finally {
                        DownloadSite.extra = emptyList()
                    }
                }
            }
        }
    }

    @Test
    fun namesStayInsideTheDownloadsFolder() {
        assertEquals("(invalid)", validName(".."))
        assertEquals("a_b_c", validName("a/b:c"))
        assertEquals("Ch. 1", chapterDirName("Ch. 1", " "))
        assertEquals("Group_Ch. 1", chapterDirName("Ch. 1", "Group"))
        assertEquals(240, validName("é".repeat(200)).toByteArray().size)
        assertFailsWith<ApiError> { inside(work, "../x.cbz") }
        assertFailsWith<ApiError> { inside(work, "/etc/passwd") }
    }

    private fun md5(s: String) = java.security.MessageDigest.getInstance("MD5").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
}
