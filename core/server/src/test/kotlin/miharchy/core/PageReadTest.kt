package miharchy.core

import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.readRawBytes
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import java.nio.file.Files
import java.nio.file.Path
import java.util.concurrent.CountDownLatch
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.io.path.createDirectories
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

/** A page never waits for the database thread: it is served while a write transaction is open on it. */
class PageReadTest {
    private val work = Files.createTempDirectory("pageread")
    private val png = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 1, 2, 3)

    private fun zip(file: Path, vararg entries: Pair<String, ByteArray>) {
        file.parent.createDirectories()
        ZipOutputStream(Files.newOutputStream(file)).use { z -> for ((n, b) in entries) { z.putNextEntry(ZipEntry(n)); z.write(b); z.closeEntry() } }
    }

    /** Runs [block] while a write transaction, holding an uncommitted change, is open on the database thread; [block] must finish within 5 s. */
    private suspend fun <T> whileWriting(db: Database, sql: String, block: suspend () -> T): T {
        val open = CompletableDeferred<Unit>()
        val release = CountDownLatch(1)
        val writer = kotlinx.coroutines.CoroutineScope(Dispatchers.Default).launch {
            db.run { c -> c.transaction { c.update(sql); open.complete(Unit); release.await() } }
        }
        try {
            open.await()
            return withContext(Dispatchers.Default) { withTimeout(5000) { block() } }
        } finally {
            release.countDown()
            writer.join()
        }
    }

    private fun serving(db: Database, browse: Browse, block: suspend ApplicationTestBuilder.(suspend (Long, Int) -> Pair<Int, ByteArray>) -> Unit) = testApplication {
        application { api(Core("s3cret", db, routes = browse.routes, images = browse.images)) }
        val client = createClient {}
        block { chapter, index ->
            val res = client.get("/api/page/$chapter/$index") { header("Authorization", "Bearer s3cret") }
            res.status.value to res.readRawBytes()
        }
    }

    private fun chapterRow(db: Database, source: Long, url: String, downloadPath: String? = null) = kotlinx.coroutines.runBlocking {
        db.run { c ->
            val m = c.query("INSERT INTO manga (source_id, remote_url, remote_title) VALUES (?, ?, 't') RETURNING id", source, url) { it.getLong(1) }.single()
            c.query("INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_order, state_date_fetch, download_path) VALUES (?, ?, 'c', 1, 0, 0, ?) RETURNING id", m, url, downloadPath) { it.getLong(1) }.single()
        }
    }

    @Test
    fun aDownloadedPageIsServedWhileASaveIsInFlightAndTheChapterOpenWaitsForTheSave() {
        val downloads = work.resolve("downloads")
        Database(work.resolve("core.db")).use { db ->
            val browse = Browse(db, TestHost.host, Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true), work.resolve("covers"), DownloadsFolder(downloads))
            val chapter = chapterRow(db, 7, "/downloaded")
            zip(downloads.resolve("m/c.cbz"), "001.png" to png, "002.png" to png + 9)
            serving(db, browse) { page ->
                // Not downloaded yet: the page has no .cbz and its source is not installed.
                assertNotEquals(200, page(chapter, 0).first)
                // The write that records the download has committed, so the next page comes from the .cbz.
                db.run { c -> c.update("UPDATE chapter SET download_path = 'm/c.cbz' WHERE id = ?", chapter) }
                val (status, bytes) = page(chapter, 1)
                assertEquals(200, status)
                assertContentEquals(png + 9, bytes)

                // A save is in flight on the database thread. The page still answers. The chapter open waits for the save,
                // so a chapter reopened during a slow save resumes where that save leaves it.
                val open = whileWriting(db, "UPDATE chapter SET user_last_page_read = 5 WHERE id = $chapter") {
                    val (s, b) = page(chapter, 0)
                    assertEquals(200, s)
                    assertContentEquals(png, b)
                    val reply = kotlinx.coroutines.CoroutineScope(Dispatchers.Default).async { browse.routes.call("chapter.pages", buildJsonObject { put("id", chapter) }) }
                    delay(200)
                    assertFalse(reply.isCompleted, "the chapter open must not answer before the save in flight commits")
                    reply
                }.await()
                assertEquals(2, open["pages"]!!.jsonArray.size)
                assertEquals("5", open["chapter"]!!.jsonObject["lastPageRead"].toString())
            }
        }
    }

    @Test
    fun aLocalPageIsServedWhileAWriteIsOpenAndItsPageCountLandsAfterwards() {
        val root = work.resolve("local")
        zip(root.resolve("Alpha/Chapter 1.cbz"), "1.png" to png, "2.png" to png + 9)
        Database(work.resolve("core.db")).use { db ->
            // As Main wires it: the local folder comes from the settings, read through the reader.
            val browse = Browse(db, TestHost.host, Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true), work.resolve("covers"), DownloadsFolder(work.resolve("downloads")), Local { db.read { c -> localFolder(c, root) } })
            val popular = kotlinx.coroutines.runBlocking { browse.routes.call("source.popular", buildJsonObject { put("source", "0"); put("page", 1) }) }
            val manga = popular["mangas"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
            val chapter = kotlinx.coroutines.runBlocking { browse.routes.call("manga.refresh", buildJsonObject { put("id", manga) }) }["chapters"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
            serving(db, browse) { page ->
                // The list is not cached and page_count is 0: the page fetches the list and stores its count.
                whileWriting(db, "UPDATE chapter SET user_last_page_read = 5 WHERE id = $chapter") {
                    val (s, b) = page(chapter, 1)
                    assertEquals(200, s)
                    assertContentEquals(png + 9, b)
                }
                withContext(Dispatchers.Default) {
                    withTimeout(5000) { while (db.read { c -> c.query("SELECT page_count FROM chapter WHERE id = ?", chapter) { it.getInt(1) }.single() } != 2) delay(20) }
                }
            }
        }
    }

    @Test
    fun aSourcePageIsServedWhileAWriteIsOpen() {
        Site { if (it.requestURI.path.endsWith(".png")) png else null }.use { site ->
            FixtureSite.base = site.url
            FixtureSite.chapters = listOf("/c/read")
            FixtureSite.pageGen = ""
            FixtureSite.expired = emptySet()
            TestRepo(work, "eu.kanade.tachiyomi.extension.en.fixturehttp").use { repo ->
                val (ks, key) = repo.keystore("pageread")
                repo.publish(key, 1, repo.jar(listOf(FixtureHttp::class.java), ks))
                Database(work.resolve("core.db")).use { db ->
                    val extensions = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
                    kotlinx.coroutines.runBlocking {
                        extensions.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                        extensions.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
                    }
                    fun browse() = Browse(db, TestHost.host, extensions, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                    val first = browse()
                    val chapter = kotlinx.coroutines.runBlocking {
                        val source = first.routes.call("source.list")["sources"]!!.jsonArray.last().jsonObject["id"]!!.jsonPrimitive.content
                        val manga = first.routes.call("source.popular", buildJsonObject { put("source", source); put("page", 1) })["mangas"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long
                        first.routes.call("manga.refresh", buildJsonObject { put("id", manga) })["chapters"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
                    }
                    // The chapter was opened, so its list is cached and its count stored.
                    kotlinx.coroutines.runBlocking { first.routes.call("chapter.pages", buildJsonObject { put("id", chapter) }) }
                    serving(db, first) { page ->
                        whileWriting(db, "UPDATE chapter SET user_last_page_read = 5 WHERE id = $chapter") {
                            val (s, b) = page(chapter, 1)
                            assertEquals(200, s)
                            assertContentEquals(png, b)
                        }
                    }
                    // After a restart the list is gone from memory and the count is lost: the page fetches the list and still does not wait.
                    kotlinx.coroutines.runBlocking { db.run { c -> c.update("UPDATE chapter SET page_count = 0 WHERE id = ?", chapter) } }
                    serving(db, browse()) { page ->
                        whileWriting(db, "UPDATE chapter SET user_last_page_read = 6 WHERE id = $chapter") {
                            assertContentEquals(png, page(chapter, 0).second)
                        }
                        withContext(Dispatchers.Default) {
                            withTimeout(5000) { while (db.read { c -> c.query("SELECT page_count FROM chapter WHERE id = ?", chapter) { it.getInt(1) }.single() } != 2) delay(20) }
                        }
                    }
                }
            }
        }
    }

    @Test
    fun anIncognitoChapterOpenStopsTheFillAnEarlierReadStarted() {
        val filling = CountDownLatch(1)
        val release = CountDownLatch(1)
        val asked = java.util.Collections.synchronizedList(mutableListOf<String>())
        Site {
            asked += it.requestURI.path
            if (it.requestURI.path == "/page1.png") { filling.countDown(); release.await() }
            png
        }.use { site ->
            FixtureSite.base = site.url
            FixtureSite.chapters = listOf("/c/read")
            FixtureSite.pageGen = ""
            FixtureSite.expired = emptySet()
            FixtureSite.pageCount = 3
            try {
                TestRepo(work, "eu.kanade.tachiyomi.extension.en.fixturehttp").use { repo ->
                    val (ks, key) = repo.keystore("fillstop")
                    repo.publish(key, 1, repo.jar(listOf(FixtureHttp::class.java), ks))
                    Database(work.resolve("core.db")).use { db ->
                        val extensions = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
                        kotlinx.coroutines.runBlocking {
                            extensions.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                            extensions.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
                        }
                        val browse = Browse(db, TestHost.host, extensions, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                        val chapter = kotlinx.coroutines.runBlocking {
                            val source = browse.routes.call("source.list")["sources"]!!.jsonArray.last().jsonObject["id"]!!.jsonPrimitive.content
                            val manga = browse.routes.call("source.popular", buildJsonObject { put("source", source); put("page", 1) })["mangas"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long
                            browse.routes.call("manga.refresh", buildJsonObject { put("id", manga) })["chapters"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
                        }
                        serving(db, browse) { page ->
                            assertEquals(200, page(chapter, 0).first)
                            withContext(Dispatchers.IO) { assertTrue(filling.await(5, java.util.concurrent.TimeUnit.SECONDS), "the fill never asked for page 1") }
                            browse.routes.call("chapter.pages", buildJsonObject { put("id", chapter); put("private", true) })
                            release.countDown()
                            withContext(Dispatchers.Default) { delay(500) }
                            assertFalse("/page2.png" in asked, "the fill went on after the incognito open: $asked")
                        }
                    }
                }
            } finally {
                release.countDown()
                FixtureSite.pageCount = 2
            }
        }
    }
}
