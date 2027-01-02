package miharchy.core

import android.app.Application
import android.content.Context
import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import eu.kanade.tachiyomi.data.track.kavita.Kavita
import eu.kanade.tachiyomi.data.track.komga.Komga
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.SMangaUpdate
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import okhttp3.OkHttpClient
import java.net.InetSocketAddress
import java.nio.file.Files
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.test.fail
import eu.kanade.tachiyomi.extension.all.kavita.Kavita as KavitaSource
import eu.kanade.tachiyomi.extension.all.komga.Komga as KomgaSource

/** A source on a server of its own; the enhanced trackers accept the subclasses named like Keiyoushi's. */
abstract class ServerSource(override val baseUrl: String, override val name: String) : HttpSource() {
    override val lang = "all"
    override val supportsLatest = false
    override val client = OkHttpClient()
    override suspend fun getPopularManga(page: Int) = MangasPage(emptyList(), false)
    override suspend fun getLatestUpdates(page: Int) = getPopularManga(page)
    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList) = getPopularManga(page)
    override suspend fun getMangaUpdate(manga: SManga, chapters: List<SChapter>, needsDetails: Boolean, needsChapters: Boolean) = SMangaUpdate(manga, emptyList())
    override suspend fun getPageList(chapter: SChapter) = emptyList<Page>()
    override fun getMangaUrl(manga: SManga) = manga.url
    override fun getChapterUrl(chapter: SChapter) = chapter.url
}

class PlainSource(baseUrl: String) : ServerSource(baseUrl, "Plain (enhanced test)")

/** A local server whose [handle] answers a request and its body with a status and a body; 204 sends no body. */
private class Server(val handle: (HttpExchange, String) -> Pair<Int, String>) : AutoCloseable {
    private val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0).apply {
        createContext("/") { ex ->
            val (code, text) = handle(ex, ex.requestBody.readAllBytes().toString(Charsets.UTF_8))
            val bytes = text.toByteArray()
            ex.sendResponseHeaders(code, if (code == 204 || bytes.isEmpty()) -1 else bytes.size.toLong())
            if (code != 204 && bytes.isNotEmpty()) ex.responseBody.write(bytes)
            ex.close()
        }
        start()
    }
    val url = "http://127.0.0.1:${server.address.port}"
    override fun close() = server.stop(0)
}

/** Komga and Kavita (#439) through local servers: bound with no search, progress both ways, their own source only. */
class EnhancedTrackersTest {
    private val work = Files.createTempDirectory("enhanced")

    private fun obj(vararg pairs: Pair<String, Any>) = buildJsonObject {
        for ((k, v) in pairs) put(k, when (v) {
            is List<*> -> JsonArray(v.map { JsonPrimitive(it as Number) })
            is Number -> JsonPrimitive(v)
            else -> JsonPrimitive(v.toString())
        })
    }

    private suspend fun Map<String, Route>.fails(name: String, input: JsonObject): ApiError =
        try { getValue(name)(input); fail("$name should fail") } catch (e: ApiError) { e }

    /** A manga of [sourceId] at [url], out of the library, with chapters 1..[chapters], the first [read] of them read. */
    private suspend fun manga(db: Database, sourceId: Long, url: String, chapters: Int, read: Int): Long = db.run { c ->
        val id = c.query("INSERT INTO manga (source_id, remote_url, remote_title) VALUES (?, ?, 'M') RETURNING id", sourceId, url) { it.getLong(1) }.single()
        c.batch("INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_order, state_date_fetch, user_read) VALUES (?, ?, ?, ?, ?, 0, ?)",
            (1..chapters).map { i -> listOf(id, "/c/$id/$i", "Ch. $i", i.toDouble(), chapters - i, if (i <= read) 1 else 0) })
        id
    }

    private suspend fun readState(db: Database, mangaId: Long) =
        db.run { c -> c.query("SELECT user_read FROM chapter WHERE manga_id = ? ORDER BY remote_chapter_number", mangaId) { it.getInt(1) == 1 } }

    private suspend fun Map<String, Route>.tracks(mangaId: Long) = call("track.list", obj("mangaIds" to listOf(mangaId)))["tracks"]!!.jsonArray.map { it.jsonObject }

    private fun JsonObject.n(k: String) = this[k]!!.jsonPrimitive.double

    @Test
    fun komgaBindsOnLibraryAddWithNoSearchAndSyncsReadProgressBothWays() = runBlocking {
        TestHost.host
        // The server's last read book, as Komga's continuous read number.
        val read = AtomicReference(2.0)
        val keys = CopyOnWriteArrayList<String?>()
        val puts = CopyOnWriteArrayList<String>()
        Server { ex, body ->
            keys += ex.requestHeaders.getFirst("X-API-Key")
            val r = read.get().toInt()
            when (ex.requestMethod to ex.requestURI.path) {
                "GET" to "/api/v1/series/S1" -> 200 to """{"id":"S1","metadata":{"title":"Blame!","summary":"Cities","status":"ENDED","titleSort":"x"}}"""
                "GET" to "/api/v2/series/S1/read-progress/tachiyomi" ->
                    200 to """{"booksCount":5,"booksReadCount":$r,"booksUnreadCount":${5 - r},"booksInProgressCount":0,"lastReadContinuousNumberSort":${read.get()},"maxNumberSort":5.0}"""
                "PUT" to "/api/v2/series/S1/read-progress/tachiyomi" -> {
                    puts += body
                    read.set(Regex("[0-9.]+").find(body)!!.value.toDouble())
                    204 to ""
                }
                else -> 404 to ""
            }
        }.use { site ->
            Database(work.resolve("komga.db")).use { db ->
                val komga = KomgaSource("${site.url}/api", "Komga (enhanced test)")
                val plain = PlainSource(site.url)
                // Another Komga source whose shorter address also holds the manga, listed first: the longer address wins.
                val shorter = KomgaSource(site.url, "Komga (shorter test)", key = "other-account")
                val sources = { listOf(shorter, komga, plain) }
                val trackers = Trackers(db, listOf(Komga(OkHttpClient(), TrackerStore(db).of(6), sources)), sources)
                val routes = trackers.routes
                val url = "${site.url}/api/v1/series/S1"
                val m = manga(db, komga.id, url, chapters = 5, read = 1)
                val elsewhere = manga(db, plain.id, url, chapters = 5, read = 0)

                assertEquals(listOf(6L), trackers.enhanced)
                // Listed as enhanced, with its installed source; while off it binds nothing.
                val listed = routes.call("tracker.list")["trackers"]!!.jsonArray.single().jsonObject
                assertTrue(listed["enhanced"]!!.jsonPrimitive.boolean)
                assertEquals(listOf(shorter.id.toString(), komga.id.toString()), listed["sourceIds"]!!.jsonArray.map { it.jsonPrimitive.content })
                trackers.bindEnhanced(listOf(m))
                assertTrue(routes.tracks(m).isEmpty())
                assertEquals(Kind.invalid, routes.fails("track.bind", obj("mangaId" to m, "trackerId" to 6)).kind)
                // { trackerId } alone turns it on.
                assertTrue(routes.call("tracker.login", obj("trackerId" to 6))["tracker"]!!.jsonObject["isLoggedIn"]!!.jsonPrimitive.boolean)

                // Adding to the library reports the manga once; the bind needs no search, and the server's two read
                // books mark chapter 2 read here. Nothing here is ahead, so nothing is pushed.
                val added = mutableListOf<Long>()
                val library = Library(db, Extensions(db, TestHost.host, work.resolve("extensions")), added = { added += it }).routes
                library.call("manga.update", buildJsonObject { put("ids", JsonArray(listOf(JsonPrimitive(m)))); put("inLibrary", true) })
                library.call("manga.update", buildJsonObject { put("ids", JsonArray(listOf(JsonPrimitive(m)))); put("inLibrary", true) })
                assertEquals(listOf(m), added)
                trackers.bindEnhanced(added)
                val bound = routes.tracks(m).single()
                assertEquals("Blame!", bound["title"]!!.jsonPrimitive.content)
                assertEquals(url, bound["remoteUrl"]!!.jsonPrimitive.content)
                assertEquals(listOf(2.0, 5.0, Komga.READING.toDouble()), listOf(bound.n("lastChapterRead"), bound.n("totalChapters"), bound.n("status")))
                assertEquals(listOf(true, true, false, false, false), readState(db, m))
                assertTrue(puts.isEmpty())

                // Reading here: track.progress sends the server the highest read chapter.
                db.run { c -> c.update("UPDATE chapter SET user_read = 1 WHERE manga_id = ? AND remote_chapter_number <= 4", m) }
                assertTrue(routes.call("track.progress", obj("mangaIds" to listOf(m)))["failed"]!!.jsonArray.isEmpty())
                assertEquals("""{"lastBookNumberSortRead":4.0}""", puts.single())
                assertEquals(4.0, routes.tracks(m).single().n("lastChapterRead"))

                // Read on the server: track.refresh marks chapter 5 read here.
                read.set(5.0)
                val refreshed = routes.call("track.refresh", obj("mangaIds" to listOf(m)))
                assertTrue(refreshed["failed"]!!.jsonArray.isEmpty())
                val done = refreshed["tracks"]!!.jsonArray.single().jsonObject
                assertEquals(listOf(5.0, Komga.COMPLETED.toDouble()), listOf(done.n("lastChapterRead"), done.n("status")))
                assertEquals(List(5) { true }, readState(db, m))

                // Every request carried the Komga source's own login.
                assertTrue(keys.isNotEmpty() && keys.all { it == "komga-secret" }, keys.toString())

                // Only a manga of a Komga source: never another source's, even at the same address.
                trackers.bindEnhanced(listOf(elsewhere))
                assertTrue(routes.tracks(elsewhere).isEmpty())
                assertEquals(Kind.invalid, routes.fails("track.bind", obj("mangaId" to elsewhere, "trackerId" to 6)).kind)
                assertEquals(Kind.source, routes.fails("track.search", obj("trackerId" to 6, "query" to "Blame")).kind)
            }
        }
    }

    @Test
    fun komgaSaysSoWhenNoKomgaSourceServesTheManga() = runBlocking {
        TestHost.host
        Database(work.resolve("unset.db")).use { db ->
            // The source's address is another server than the manga's.
            val komga = KomgaSource("http://127.0.0.1:1", "Komga (unset test)")
            val sources = { listOf(komga) }
            val trackers = Trackers(db, listOf(Komga(OkHttpClient(), TrackerStore(db).of(6), sources)), sources)
            val routes = trackers.routes
            routes.call("tracker.login", obj("trackerId" to 6))
            val m = manga(db, komga.id, "http://127.0.0.1:2/api/v1/series/S1", chapters = 2, read = 0)
            val e = routes.fails("track.bind", obj("mangaId" to m, "trackerId" to 6))
            assertEquals(Kind.source, e.kind)
            assertTrue("No Komga source" in e.message.orEmpty(), e.message)
            // On a library add the failure is only logged.
            trackers.bindEnhanced(listOf(m))
            assertTrue(routes.tracks(m).isEmpty())
            assertEquals(List(2) { false }, readState(db, m))
        }
    }

    @Test
    fun kavitaSignsInWithTheSourcesApiKeyAndCatchesUpBothWays() = runBlocking {
        TestHost.host
        val latest = AtomicReference<Double?>(null)
        val issued = AtomicInteger()
        val valid = AtomicReference("")
        val marks = CopyOnWriteArrayList<String>()
        Server { ex, _ ->
            val query = ex.requestURI.rawQuery.orEmpty()
            if (ex.requestURI.path == "/api/Plugin/authenticate") {
                if (ex.requestMethod != "POST" || query != "apiKey=key%20one&pluginName=Tachiyomi-Kavita") return@Server 401 to ""
                valid.set("jwt${issued.incrementAndGet()}")
                return@Server 200 to """{"username":"u","token":"${valid.get()}","apiKey":"k"}"""
            }
            if (ex.requestHeaders.getFirst("Authorization") != "Bearer ${valid.get()}") return@Server 401 to ""
            when (ex.requestURI.path) {
                "/api/Series/7" -> 200 to """{"id":7,"name":"Vagabond","pages":30,"pagesRead":${if (latest.get() == null) 0 else 10},"format":1,"libraryId":1,"thumbnailUrl":"t"}"""
                "/api/Series/volumes" -> 200 to """[{"id":1,"number":1,"chapters":[{"number":"1"},{"number":"2"},{"number":"3"}]},{"id":2,"chapters":[]}]"""
                "/api/Tachiyomi/latest-chapter" -> latest.get()?.let { 200 to """{"number":"$it"}""" } ?: (204 to "")
                "/api/Tachiyomi/mark-chapter-until-as-read" -> {
                    marks += query
                    latest.set(Regex("chapterNumber=([0-9.]+)").find(query)!!.groupValues[1].toDouble())
                    200 to ""
                }
                else -> 404 to ""
            }
        }.use { site ->
            Database(work.resolve("kavita.db")).use { db ->
                val kavita = KavitaSource(site.url, "Kavita (enhanced test)")
                val settings = Application().getSharedPreferences("source_${kavita.id}", Context.MODE_PRIVATE)
                settings.edit().putString("APIURL", "${site.url}/api").putString("APIKEY", "key one").commit()
                val sources = { listOf(kavita) }
                val routes = Trackers(db, listOf(Kavita(OkHttpClient(), TrackerStore(db).of(8), sources)), sources).routes
                routes.call("tracker.login", obj("trackerId" to 8))
                val m = manga(db, kavita.id, "${site.url}/api/Series/7", chapters = 3, read = 2)

                // Enter in the tracking panel: a bind with no remoteId. The server has nothing read and Miharchy has
                // chapters 1 and 2, so the server takes 2.
                val bound = routes.call("track.bind", obj("mangaId" to m, "trackerId" to 8))["track"]!!.jsonObject
                assertEquals(listOf(2.0, 3.0), listOf(bound.n("lastChapterRead"), bound.n("totalChapters")))
                assertEquals(listOf("seriesId=7&chapterNumber=2.0"), marks)
                assertEquals(1, issued.get())

                // The server forgot the token: one 401, a fresh token, and the refresh goes on. Its chapter 3 marks
                // chapter 3 read here.
                valid.set("restarted")
                latest.set(3.0)
                val refreshed = routes.call("track.refresh", obj("mangaIds" to listOf(m)))
                assertTrue(refreshed["failed"]!!.jsonArray.isEmpty(), refreshed.toString())
                assertEquals(3.0, refreshed["tracks"]!!.jsonArray.single().jsonObject.n("lastChapterRead"))
                assertEquals(List(3) { true }, readState(db, m))
                assertEquals(2, issued.get())

                // A key the server refuses, then a source with no address: each is an error that never quotes the key.
                settings.edit().putString("APIKEY", "bad key").commit()
                val refused = routes.call("track.refresh", obj("mangaIds" to listOf(m)))["failed"]!!.jsonArray.single().jsonObject["message"]!!.jsonPrimitive.content
                assertTrue("did not accept the source's API key" in refused && "bad key" !in refused, refused)
                settings.edit().putString("APIURL", "").commit()
                val unset = routes.call("track.refresh", obj("mangaIds" to listOf(m)))["failed"]!!.jsonArray.single().jsonObject["message"]!!.jsonPrimitive.content
                assertTrue("No Kavita source" in unset, unset)
                assertFalse(routes.tracks(m).isEmpty())
            }
        }
    }
}
