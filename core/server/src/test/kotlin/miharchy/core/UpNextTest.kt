package miharchy.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import java.nio.file.Files
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals

// Times in seconds, as the window's tests had them; the database stores milliseconds, half a second in, so a cut is seen.
private const val NOW = 1_790_000_000L
private const val DAY = 86_400L

private class Chap(
    val id: Long, val order: Int, val read: Boolean = false, val readAt: Long = 0, val fetched: Long = NOW - 100 * DAY, val page: Int = 0, val pages: Int = 0,
    val disk: Boolean = false, val bookmarked: Boolean = false, val scanlator: String? = null, val number: Double = order.toDouble(), val upload: Long = 0, val name: String = "Ch. $order",
)

/** [installed]: its source is one core has. [meta]: the manga's own metas. */
private class Mg(val id: Long, val chapters: List<Chap>, val title: String = "M$id", val joined: Long = NOW - 200 * DAY, val installed: Boolean = true, val meta: Map<String, String> = emptyMap())

class UpNextTest {
    private val db = Database(Files.createTempDirectory("upnext").resolve("core.db"))

    @AfterTest
    fun close() = db.close()

    private fun ch(id: Long, order: Int, vararg o: Pair<String, Any>): Chap {
        val m = o.toMap()
        return Chap(id, order, read = m["read"] as? Boolean ?: false, readAt = m["readAt"] as? Long ?: 0, fetched = m["fetched"] as? Long ?: (NOW - 100 * DAY), page = m["page"] as? Int ?: 0,
            pages = m["pages"] as? Int ?: 0, disk = m["disk"] as? Boolean ?: false, bookmarked = m["bookmarked"] as? Boolean ?: false, scanlator = m["scanlator"] as? String)
    }
    private fun done(id: Long, order: Int, at: Long = NOW - 50 * DAY, vararg o: Pair<String, Any>) = ch(id, order, "read" to true, "readAt" to at, *o)
    private fun unread(from: Long, n: Int) = (0 until n).map { ch(from + it, (from + it).toInt()) }

    /** The library as core would hold it. Each call replaces the last. */
    private fun seed(mangas: List<Mg>, global: Map<String, String> = emptyMap()) = runBlocking {
        db.run { c ->
            c.update("DELETE FROM manga")
            c.update("DELETE FROM metas")
            for ((k, v) in global) c.update("INSERT INTO metas (scope, owner, key, value) VALUES ('global', 0, ?, ?)", k, v)
            for (m in mangas) {
                c.update("INSERT INTO manga (id, source_id, remote_url, remote_title, user_favorite_at) VALUES (?, ?, ?, ?, ?)", m.id, if (m.installed) 0 else 99, "/m/${m.id}", m.title, m.joined * 1000 + 500)
                for ((k, v) in m.meta) c.update("INSERT INTO metas (scope, owner, key, value) VALUES ('manga', ?, ?, ?)", m.id, k, v)
                c.batch(
                    """INSERT INTO chapter (id, manga_id, remote_url, remote_name, remote_scanlator, remote_chapter_number, remote_date_upload, remote_order, user_read, user_bookmark,
                                            user_last_page_read, state_date_fetch, page_count, download_path) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    m.chapters.map { listOf(it.id, m.id, "/c/${it.id}", it.name, it.scanlator, it.number, it.upload, -it.order, if (it.read) 1 else 0, if (it.bookmarked) 1 else 0, it.page, it.fetched * 1000 + 500, it.pages, if (it.disk) "d/x.cbz" else null) },
                )
                c.batch("INSERT INTO history (manga_id, chapter_id, read_at) VALUES (?, ?, ?)", m.chapters.filter { it.readAt > 0 }.map { listOf(m.id, it.id, it.readAt * 1000 + 500) })
            }
        }
    }

    private fun rank(downloadedOnly: Boolean = false): List<JsonObject> = runBlocking { db.read { c -> upNextEntries(c, setOf("0"), downloadedOnly, NOW * 1000) } }
    private fun picks(downloadedOnly: Boolean = false) = rank(downloadedOnly).map { it["mangaId"]!!.jsonPrimitive.long to it["chapterId"]!!.jsonPrimitive.long }

    @Test
    fun eachEntryCarriesItsTierTitleNextChapterAndWhatItsReasonNeeds() {
        val partly = Mg(1, listOf(done(11, 1, NOW - DAY), Chap(12, 2, page = 3, pages = 20, readAt = NOW - DAY)), "Partly")
        val close = Mg(2, listOf(done(21, 1, NOW - 2 * DAY)) + unread(22, 3), "Close")
        val fresh = Mg(3, listOf(Chap(31, 1, fetched = NOW - 2 * DAY)), "Fresh")
        seed(listOf(fresh, close, partly))
        fun entry(vararg o: Pair<String, Any>) = buildJsonObject { for ((k, v) in o) put(k, if (v is String) JsonPrimitive(v) else JsonPrimitive(v as Number)) }
        assertEquals(
            listOf(
                entry("mangaId" to 1, "chapterId" to 12, "tier" to 1, "title" to "Partly", "chapter" to "Ch. 2", "page" to 3, "pages" to 20, "unread" to 1, "update" to NOW - 100 * DAY),
                entry("mangaId" to 2, "chapterId" to 22, "tier" to 2, "title" to "Close", "chapter" to "Ch. 22", "page" to 0, "pages" to 0, "unread" to 3, "update" to NOW - 100 * DAY),
                entry("mangaId" to 3, "chapterId" to 31, "tier" to 3, "title" to "Fresh", "chapter" to "Ch. 1", "page" to 0, "pages" to 0, "unread" to 1, "update" to NOW - 2 * DAY),
            ),
            rank(),
        )
    }

    @Test
    fun aPartlyReadNextChapterComesBeforeAMangaCloseToCaughtUp() {
        seed(listOf(Mg(1, listOf(done(11, 1, NOW - DAY), ch(12, 2))), Mg(2, listOf(done(21, 1, NOW - 9 * DAY), ch(22, 2, "page" to 4, "readAt" to NOW - 9 * DAY)))))
        assertEquals(listOf(2L to 22L, 1L to 12L), picks())
    }

    @Test
    fun aStartedMangaWithMoreThanFiveUnreadAndNoFreshUpdateIsLeftOut() {
        seed(listOf(Mg(1, listOf(done(100, 0)) + unread(1, 5)), Mg(2, listOf(done(200, 0, NOW - DAY)) + unread(1001, 6)), Mg(3, unread(301, 2))))
        assertEquals(listOf(1L to 1L), picks())
    }

    @Test
    fun aFreshUpdateAddsAMangaAfterTheStartedOnesTheNewestUpdateFirst() {
        val close = Mg(1, listOf(done(11, 1, NOW - 30 * DAY), ch(12, 2)))
        val archive = Mg(2, listOf(done(200, 0, NOW - DAY)) + unread(201, 6) + Chap(207, 207, fetched = NOW - 6 * DAY))
        val fresh = Mg(3, listOf(Chap(31, 1, fetched = NOW - DAY)))
        val old = Mg(4, listOf(Chap(41, 1, fetched = NOW - 8 * DAY)))
        val beforeLibrary = Mg(5, listOf(Chap(51, 1, fetched = NOW - DAY)), joined = NOW - DAY + 10)
        seed(listOf(archive, old, fresh, close, beforeLibrary))
        assertEquals(listOf(1L to 12L, 3L to 31L, 2L to 201L), picks())
    }

    @Test
    fun aMangaWhoseSourceIsNotInstalledIsLeftOut() {
        seed(listOf(Mg(1, listOf(done(11, 1, NOW - DAY), ch(12, 2)), installed = false), Mg(2, listOf(done(21, 1, NOW - 9 * DAY), ch(22, 2)))))
        assertEquals(listOf(2L to 22L), picks())
    }

    @Test
    fun aMangaHiddenOnHistoryLeavesTheStartedTiersUntilItGetsAFreshUpdate() {
        val at = NOW - 9 * DAY
        fun hidden(id: Long, vararg o: Pair<String, Any>) = Mg(id, listOf(done(id * 10 + 1, 1, at), ch(id * 10 + 2, 2, "page" to 3, "readAt" to at, *o)), meta = mapOf("miharchy.historyHiddenAt" to "$at"))
        seed(listOf(hidden(1)))
        assertEquals(emptyList(), picks(), "hidden, nothing new")
        seed(listOf(hidden(2, "fetched" to NOW - DAY)))
        assertEquals(listOf(2L to 22L), picks(), "a fresh update brings it back")
        seed(listOf(Mg(3, listOf(done(31, 1, at), ch(32, 2, "page" to 3, "readAt" to at + 60)), meta = mapOf("miharchy.historyHiddenAt" to "$at"))))
        assertEquals(listOf(3L to 32L), picks(), "opened again after the hide")
        seed(listOf(Mg(4, listOf(done(41, 1, at), ch(42, 2)))), mapOf("miharchy.historyClearedAt" to "$at"))
        assertEquals(emptyList(), picks(), "History cleared")
    }

    @Test
    fun aMangaWithChaptersMarkedReadButNeverOpenedIsCloseToCaughtUpAfterTheOpenedOnes() {
        seed(listOf(Mg(1, listOf(ch(11, 1, "read" to true), ch(12, 2))), Mg(2, listOf(done(21, 1, NOW - 90 * DAY), ch(22, 2)))))
        assertEquals(listOf(2L to 22L, 1L to 12L), picks())
    }

    @Test
    fun withDownloadedOnlyOnItOffersTheNextUnreadChapterOnDiskAndDropsAMangaWithNone() {
        seed(listOf(Mg(1, listOf(done(11, 1, NOW - DAY), ch(12, 2), ch(13, 3, "disk" to true))), Mg(2, listOf(done(21, 1, NOW - 2 * DAY), ch(22, 2)))))
        assertEquals(listOf(1L to 12L, 2L to 22L), picks())
        assertEquals(listOf(1L to 13L), picks(downloadedOnly = true))
    }

    @Test
    fun theMangasOwnChapterFiltersAndExcludedScanlatorsBeatTheGlobalDefaults() {
        fun chapters() = listOf(done(10, 0, NOW - DAY), ch(11, 1, "scanlator" to "Bad"), ch(12, 2, "bookmarked" to true), ch(13, 3))
        val excluded = "miharchy.excludedScanlators" to "[\"Bad\"]"
        val bookmarked = { v: String -> "miharchy.chapterFilterBookmarked" to v }
        seed(listOf(Mg(1, chapters())))
        assertEquals(listOf(1L to 11L), picks())
        seed(listOf(Mg(1, chapters(), meta = mapOf(excluded))))
        assertEquals(listOf(1L to 12L), picks())
        seed(listOf(Mg(1, chapters(), meta = mapOf(excluded))), mapOf(bookmarked("exclude")))
        assertEquals(listOf(1L to 13L), picks(), "a global default applies")
        seed(listOf(Mg(1, chapters(), meta = mapOf(excluded, bookmarked("off")))), mapOf(bookmarked("exclude")))
        assertEquals(listOf(1L to 12L), picks(), "the manga's own choice wins")
        seed(listOf(Mg(1, chapters(), meta = mapOf(bookmarked("bogus")))), mapOf(bookmarked("exclude")))
        assertEquals(listOf(1L to 11L), picks(), "a value outside the choices counts as unset, and the global one is not tried")
    }

    @Test
    fun itCountsOnlyTheUnreadChaptersItsFiltersLeave() {
        val six = listOf(done(10, 0, NOW - DAY)) + unread(1, 5) + ch(6, 6, "scanlator" to "Bad")
        seed(listOf(Mg(1, six)))
        assertEquals(emptyList(), picks(), "6 unread")
        seed(listOf(Mg(1, six, meta = mapOf("miharchy.excludedScanlators" to "[\"Bad\"]"))))
        assertEquals(listOf(1L to 1L), picks(), "5 after the filter")
    }

    @Test
    fun theNextChapterFollowsTheChosenSortInEitherDirection() {
        val chapters = listOf(done(10, 0, NOW - DAY), Chap(1, 1, number = 30.0, upload = 5), Chap(2, 2, number = 10.0, upload = 9), Chap(3, 3, number = 20.0, upload = 1))
        for ((sort, expected) in listOf("source" to 1L, "number" to 2L, "uploadDate" to 3L)) for (dir in listOf("asc", "desc")) {
            seed(listOf(Mg(1, chapters, meta = mapOf("miharchy.chapterSort" to sort, "miharchy.chapterSortDirection" to dir))))
            assertEquals(listOf(1L to expected), picks(), "$sort $dir")
        }
    }

    @Test
    fun itIsEmptyForAnEmptyLibrary() {
        seed(emptyList())
        assertEquals(emptyList(), picks())
    }

    @Test
    fun mangaWithEqualTimesKeepTheLibrarysOrder() {
        val at = NOW - 3 * DAY
        seed(listOf(Mg(1, listOf(done(11, 1, at), ch(12, 2)), "b"), Mg(2, listOf(done(21, 1, at), ch(22, 2)), "A"), Mg(3, listOf(done(31, 1, at), ch(32, 2)), "a")))
        assertEquals(listOf(2L to 22L, 3L to 32L, 1L to 12L), picks(), "A and a, then b, by name ignoring case, then id")
    }

    /** The libraries in `upnext-golden.json` and what the window's own ranking made of them before core took it over. */
    @Test
    fun coreRanksLikeTheWindowDid() {
        val golden = Json.parseToJsonElement(javaClass.getResource("/upnext-golden.json")!!.readText()).jsonObject
        val cases = golden["cases"]!!.jsonArray.map { it.jsonObject }
        assertEquals(30, cases.size)
        for ((n, case) in cases.withIndex()) {
            val global = case["global"]!!.jsonArray.associate { it.jsonObject["key"]!!.jsonPrimitive.content to it.jsonObject["value"]!!.jsonPrimitive.content }
            val mangas = case["mangas"]!!.jsonArray.map { it.jsonObject }.map { m ->
                Mg(m["id"]!!.jsonPrimitive.long, m["chapters"]!!.jsonArray.map { it.jsonObject }.map { c ->
                    Chap(c["id"]!!.jsonPrimitive.long, c["sourceOrder"]!!.jsonPrimitive.int, c["isRead"]!!.jsonPrimitive.boolean, c["lastReadAt"]!!.jsonPrimitive.long, c["fetchedAt"]!!.jsonPrimitive.long,
                        c["lastPageRead"]!!.jsonPrimitive.int, c["pageCount"]!!.jsonPrimitive.int, c["isDownloaded"]!!.jsonPrimitive.boolean, c["isBookmarked"]!!.jsonPrimitive.boolean,
                        (c["scanlator"] as? JsonPrimitive)?.takeIf { it.isString }?.content, c["chapterNumber"]!!.jsonPrimitive.double, c["uploadDate"]!!.jsonPrimitive.long, c["name"]!!.jsonPrimitive.content)
                }, m["title"]!!.jsonPrimitive.content, m["inLibraryAt"]!!.jsonPrimitive.long, m["source"] is JsonObject,
                    m["meta"]!!.jsonArray.associate { it.jsonObject["key"]!!.jsonPrimitive.content to it.jsonObject["value"]!!.jsonPrimitive.content })
            }
            seed(mangas, global)
            val now = golden["now"]!!.jsonPrimitive.long
            val got = runBlocking { db.read { c -> upNextEntries(c, setOf("0"), case["downloadedOnly"]!!.jsonPrimitive.boolean, now) } }
            assertEquals(case["expected"]!!.jsonArray.toList(), got, "case $n")
        }
        assertEquals(94, cases.sumOf { it["expected"]!!.jsonArray.size })
    }

    @Test
    fun theRouteAnswersEntriesAndRefusesAnythingButABooleanForDownloadedOnly() = runBlocking {
        val routes = Library(db, Extensions(db, TestHost.host, Files.createTempDirectory("upnext-ext"))).routes
        val now = System.currentTimeMillis() / 1000
        db.run { c ->
            c.update("DELETE FROM manga")
            c.update("INSERT INTO manga (id, source_id, remote_url, remote_title, user_favorite_at) VALUES (1, 0, '/m/1', 'Route', ?)", (now - 30 * DAY) * 1000)
            c.update("INSERT INTO chapter (id, manga_id, remote_url, remote_name, remote_chapter_number, remote_order, state_date_fetch, page_count) VALUES (5, 1, '/c/5', 'Ch. 5', 5, 0, ?, 12)", (now - DAY) * 1000)
        }
        val entries = routes.getValue("upNext.list")(JsonObject(emptyMap())).jsonObject["entries"]!!.jsonArray
        assertEquals(listOf("Route"), entries.map { it.jsonObject["title"]!!.jsonPrimitive.content })
        assertEquals(listOf(3, 12, 1), listOf("tier", "pages", "unread").map { entries.single().jsonObject[it]!!.jsonPrimitive.int })
        assertEquals(0, routes.getValue("upNext.list")(buildJsonObject { put("downloadedOnly", true) }).jsonObject["entries"]!!.jsonArray.size, "nothing is on disk")
        val bad = runCatching { routes.getValue("upNext.list")(buildJsonObject { put("downloadedOnly", "yes") }) }.exceptionOrNull() as ApiError
        assertEquals(Kind.invalid, bad.kind)
    }

    @Test
    fun aListAfterAChapterIsMarkedReadOffersTheNextOne() = runBlocking {
        val routes = Library(db, Extensions(db, TestHost.host, Files.createTempDirectory("upnext-ext"))).routes
        val now = System.currentTimeMillis() / 1000
        db.run { c ->
            c.update("INSERT INTO manga (id, source_id, remote_url, remote_title, user_favorite_at) VALUES (1, 0, '/m/1', 'Fresh', ?)", (now - 30 * DAY) * 1000)
            for (id in 5L..6L) {
                c.update("INSERT INTO chapter (id, manga_id, remote_url, remote_name, remote_chapter_number, remote_order, state_date_fetch, page_count) VALUES (?, 1, ?, ?, ?, ?, ?, 12)",
                    id, "/c/$id", "Ch. $id", id.toDouble(), -id, (now - DAY) * 1000)
            }
        }
        suspend fun next() = routes.getValue("upNext.list")(JsonObject(emptyMap())).jsonObject["entries"]!!.jsonArray.single().jsonObject["chapterId"]!!.jsonPrimitive.long
        assertEquals(5, next())
        routes.getValue("chapter.update")(buildJsonObject { put("ids", JsonArray(listOf(JsonPrimitive(5)))); put("isRead", true) })
        assertEquals(6, next(), "the list reads on db.read and sees the write that returned before it")
    }
}
