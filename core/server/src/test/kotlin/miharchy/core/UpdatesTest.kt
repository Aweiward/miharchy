package miharchy.core

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import java.nio.file.Files
import java.util.Collections
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class UpdatesTest {
    private val file = Files.createTempDirectory("updates").resolve("core.db")

    private fun JsonObject.n(k: String) = this[k]!!.jsonPrimitive.int
    private fun JsonObject.running() = this["isRunning"]!!.jsonPrimitive.content == "true"
    private fun cats(vararg ids: Long) = buildJsonObject { put("categories", JsonArray(ids.map(::JsonPrimitive))) }

    private suspend fun Updates.idle(): JsonObject = withTimeout(10_000) { status.first { it is JsonObject && !it.running() }.jsonObject }

    private suspend fun setMeta(db: Database, key: String, value: String) = db.run { c ->
        c.update("INSERT INTO metas (scope, owner, key, value) VALUES ('global', 0, ?, ?) ON CONFLICT (scope, owner, key) DO UPDATE SET value = excluded.value", key, value)
    }

    /** A library manga with [read] read and [unread] unread chapters; returns its id. */
    private suspend fun manga(
        db: Database, title: String, read: Int = 1, unread: Int = 0, status: Int = 1, strategy: Int = 0,
        inLibrary: Boolean = true, source: Long = 7, categories: List<Long> = emptyList(),
    ): Long = db.run { c ->
        val id = c.query(
            "INSERT INTO manga (source_id, remote_url, remote_title, remote_status, remote_update_strategy, user_favorite_at, state_initialized) VALUES (?, ?, ?, ?, ?, ?, 1) RETURNING id",
            source, "/m/$title", title, status, strategy, if (inLibrary) 1_700_000_000_000L else null,
        ) { it.getLong(1) }.single()
        c.batch("INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_order, state_date_fetch, user_read) VALUES (?, ?, ?, ?, ?, 0, ?)",
            (0 until read + unread).map { i -> listOf(id, "/m/$title/$i", "Ch. $i", i.toDouble(), i, if (i < read) 1 else 0) })
        c.batch("INSERT INTO manga_category (manga_id, category_id) VALUES (?, ?)", categories.map { listOf(id, it) })
        id
    }

    /** The reply as the wire carries it: its text, parsed. */
    private suspend fun Updates.list(since: Long) = Json.parseToJsonElement(routes.call("update.list", buildJsonObject { put("since", since) }).toString()).jsonObject

    private suspend fun category(db: Database, name: String, include: String): Long = db.run { c ->
        c.query("INSERT INTO category (name, `order`, include_in_update) VALUES (?, (SELECT max(`order`) + 1 FROM category), ?) RETURNING id", name, include) { it.getLong(1) }.single()
    }

    @Test
    fun aRunPicksTheMangaTheFiltersAndCategoriesLeave() = runBlocking {
        Database(file).use { db ->
            val excluded = category(db, "Dropped", "EXCLUDE")
            val done = manga(db, "Done")
            manga(db, "Unread", unread = 2)
            manga(db, "Completed", status = 2)
            manga(db, "Not started", read = 0)
            manga(db, "Once", strategy = 1)
            manga(db, "Elsewhere", inLibrary = false)
            val dropped = manga(db, "Dropped one", categories = listOf(excluded))
            val both = manga(db, "Both", categories = listOf(category(db, "Reading", "UNSET"), excluded))
            val refreshed = Collections.synchronizedList(mutableListOf<Long>())
            Updates(db, { id, _ -> refreshed += id }, tick = 3_600_000).use { u ->
                fun counts(s: JsonObject) = listOf(s.n("totalJobs"), s.n("skippedMangasCount"))
                // Settings.js's defaults: all three skip filters on.
                assertEquals(listOf(1, 5), counts(u.routes.call("update.start")))
                assertEquals(listOf(1, 1, 5), u.idle().let { listOf(it.n("finishedJobs")) + counts(it) })
                assertEquals(listOf(done), refreshed)

                // Off, the update strategy and an EXCLUDE category skip; a manga only in an EXCLUDE category is not in the run at all.
                for (k in listOf("excludeUnreadChapters", "excludeNotStarted", "excludeCompleted")) setMeta(db, "miharchy.$k", "false")
                assertEquals(listOf(4, 2), counts(u.routes.call("update.start")))
                u.idle()
                // Named categories update every manga in them; Default (0) holds the manga with none.
                refreshed.clear()
                assertEquals(listOf(2, 0), counts(u.routes.call("update.start", cats(excluded))))
                u.idle()
                assertEquals(listOf(both, dropped), refreshed)
                assertEquals(listOf(4, 1), counts(u.routes.call("update.start", cats(0))))
                u.idle()
                u.routes.expect(Kind.notFound, "update.start", cats(999))

                // Once a category is INCLUDE, the whole library is only the included ones.
                val picked = category(db, "Picked", "INCLUDE")
                val chosen = manga(db, "Chosen", categories = listOf(picked))
                refreshed.clear()
                assertEquals(listOf(1, 0), counts(u.routes.call("update.start")))
                u.idle()
                assertEquals(listOf(chosen), refreshed)
            }
        }
    }

    @Test
    fun outsideTheReleasePeriodAMangaIsSkippedUntilTheSettingGoesOff() = runBlocking {
        Database(file).use { db ->
            val due = manga(db, "A due")
            val later = manga(db, "B later")
            val unknown = manga(db, "C unknown")
            val now = System.currentTimeMillis()
            db.run { c ->
                c.update("UPDATE manga SET state_chapter_next_update = ?, state_chapter_fetch_interval = 7 WHERE id = ?", now, due)
                c.update("UPDATE manga SET state_chapter_next_update = ?, state_chapter_fetch_interval = 7 WHERE id = ?", now + 3 * 86_400_000L, later)
            }
            val refreshed = Collections.synchronizedList(mutableListOf<Long>())
            Updates(db, { id, _ -> refreshed += id }, tick = 3_600_000).use { u ->
                // On by default: the manga not due counts as skipped; one with no next update yet is never skipped.
                val on = u.routes.call("update.start")
                assertEquals(listOf(2, 1), listOf(on.n("totalJobs"), on.n("skippedMangasCount")))
                u.idle()
                assertEquals(listOf(due, unknown), refreshed.sorted())

                setMeta(db, "miharchy.excludeOutsideReleasePeriod", "false")
                refreshed.clear()
                val off = u.routes.call("update.start")
                assertEquals(listOf(3, 0), listOf(off.n("totalJobs"), off.n("skippedMangasCount")))
                u.idle()
                assertEquals(listOf(due, later, unknown), refreshed.sorted())
            }
        }
    }

    @Test
    fun withTheSettingOnARunRefreshesTheTracksOfEachMangaItFetched() = runBlocking {
        Database(file).use { db ->
            val fine = manga(db, "A fine")
            val gone = manga(db, "B gone")
            val shaky = manga(db, "C shaky")
            val tracked = Collections.synchronizedList(mutableListOf<Long>())
            val fetch: suspend (Long, Boolean) -> Unit = { id, _ -> if (id == gone) throw ApiError(Kind.network, "down") }
            Updates(db, fetch, tick = 3_600_000, refreshTracks = { id -> tracked += id; if (id == shaky) throw IllegalStateException("tracker down") }).use { u ->
                // Off by default: no tracker is called.
                u.routes.call("update.start")
                u.idle()
                assertEquals(emptyList(), tracked)

                setMeta(db, "miharchy.refreshTracksOnUpdate", "true")
                u.routes.call("update.start")
                val done = u.idle()
                // Only the manga whose chapters came; a track refresh that fails never fails the manga.
                assertEquals(listOf(fine, shaky), tracked.sorted())
                assertEquals(listOf(gone), done["failed"]!!.jsonArray.map { it.jsonObject["mangaId"]!!.jsonPrimitive.long })
                assertEquals(3, done.n("finishedJobs"))
            }
        }
    }

    @Test
    fun aStopKeepsTheCountsAndAFailureDoesNotEndTheRun() = runBlocking {
        Database(file).use { db ->
            val bad = manga(db, "A bad one", source = 1)
            manga(db, "B fine", source = 1)
            val held = manga(db, "C held", source = 2)
            val gate = CompletableDeferred<Unit>()
            val reached = CompletableDeferred<Unit>()
            Updates(db, { id, _ ->
                when (id) {
                    bad -> throw ApiError(Kind.network, "The site answered HTTP 500.")
                    // As Host.call did once: a stop that comes back as a source error.
                    held -> { reached.complete(Unit); try { gate.await() } catch (e: CancellationException) { throw ApiError(Kind.source, "JobCancellationException: wrapped") } }
                    else -> {}
                }
            }, tick = 3_600_000).use { u ->
                val first = u.routes.call("update.start")
                assertEquals("true", first["started"].toString())
                assertTrue(first.running())
                reached.await()
                // Source 1's two manga finish while source 2 waits; the bad one fails and the run goes on.
                val mid = withTimeout(10_000) { u.status.first { (it as JsonObject).n("finishedJobs") == 2 }.jsonObject }
                assertTrue(mid.running())
                val failed = mid["failed"]!!.jsonArray.single().jsonObject
                assertEquals(listOf(bad.toString(), "network"), listOf(failed["mangaId"].toString(), failed["kind"]!!.jsonPrimitive.content))
                // One run at a time.
                assertEquals("false", u.routes.call("update.start")["started"].toString())
                u.routes.expect(Kind.notFound, "update.start", cats(999))

                val stopped = u.routes.call("update.stop")
                assertEquals(listOf(false, 2, 3), listOf(stopped.running(), stopped.n("finishedJobs"), stopped.n("totalJobs")))
                assertEquals("true", stopped["stopped"].toString(), "a client tells a stop from an end")
                assertEquals(1, stopped["failed"]!!.jsonArray.size, "a stop keeps the run's counts and reasons")
                assertEquals(stopped, u.routes.call("update.status"))
                val at = stopped["lastUpdateTimestamp"]!!.jsonPrimitive.long
                assertTrue(at > 1_700_000_000_000L, "lastUpdateTimestamp is in ms")

                // A new run starts the counts again.
                gate.complete(Unit)
                assertEquals("true", u.routes.call("update.start")["started"].toString())
                val ended = u.idle()
                assertEquals(listOf("3", "false"), listOf(ended["finishedJobs"].toString(), ended["stopped"].toString()))
            }
            // The last run's time survives a restart.
            Updates(db, { _, _ -> }, tick = 3_600_000).use { u -> assertTrue(u.routes.call("update.status")["lastUpdateTimestamp"]!!.jsonPrimitive.long > 0) }
        }
    }

    @Test
    fun theScheduleRunsTheLibraryAndZeroTurnsItOff() = runBlocking {
        Database(file).use { db ->
            manga(db, "Done")
            setMeta(db, "miharchy.globalUpdateInterval", "0")
            val runs = Collections.synchronizedList(mutableListOf<Long>())
            // An hour of 1 ms: an interval of 50 is 50 ms.
            Updates(db, { id, _ -> runs += id }, hour = 1, tick = 10).use { u ->
                delay(300)
                assertEquals(0, runs.size, "0 is off")
                setMeta(db, "miharchy.globalUpdateInterval", "50")
                withTimeout(10_000) { u.status.first { (it as JsonObject).n("finishedJobs") == 1 } }
                assertTrue(u.routes.call("update.status")["lastUpdateTimestamp"]!!.jsonPrimitive.long > 0)
                // The next run waits an interval from the last one.
                withTimeout(10_000) { while (runs.size < 2) delay(10) }
            }
        }
    }
    /** What the Updates view read from `library.list` and `chapter.list` before `update.list`: the same chapters, in the same order. */
    @Test
    fun theUpdateListIsTheLibrarysRecentChaptersAndTheirManga() = runBlocking {
        val work = Files.createTempDirectory("update-list")
        Database(work.resolve("core.db")).use { db ->
            val shelf = category(db, "Shelf", "UNSET")
            val a = manga(db, "A", read = 0, categories = listOf(shelf))
            val b = manga(db, "B", read = 0)
            val elsewhere = manga(db, "Elsewhere", read = 0, inLibrary = false)
            db.run { c ->
                c.update("UPDATE manga SET remote_cover = 'https://x/c.png' WHERE id = ?", a)
                c.update("INSERT INTO metas (scope, owner, key, value) VALUES ('manga', ?, 'miharchy.excludedScanlators', '[\"Slow\"]')", a)
                // Tied fetch seconds, an upload before the cut, none at all, a download, a bookmark, a page read.
                val rows = listOf(
                    listOf(a, "/a/1", 1_700_000_100_000L, 1_700_000_500_100L, 0, 0, 0, null, "Fast", 0),
                    listOf(a, "/a/2", 1_700_000_200_000L, 1_700_000_500_200L, 1, 1, 7, "d/a2.cbz", "Slow", 1),
                    listOf(a, "/a/3", 1_600_000_000_000L, 1_700_000_500_300L, 0, 0, 0, null, null, 2),
                    listOf(a, "/a/4", null, 1_700_000_500_300L, 0, 0, 0, null, null, 3),
                    listOf(b, "/b/1", 1_700_000_300_000L, 1_700_000_500_100L, 0, 0, 0, null, null, 0),
                    listOf(b, "/b/2", 1_700_000_300_000L, 1_700_000_500_100L, 1, 0, 3, null, "Fast", 1),
                    listOf(elsewhere, "/e/1", 1_700_000_300_000L, 1_700_000_500_100L, 0, 0, 0, null, null, 0),
                )
                c.batch("INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_date_upload, state_date_fetch, user_read, user_bookmark, user_last_page_read, download_path, remote_scanlator, remote_order) VALUES (?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?)",
                    rows.map { listOf(it[0], it[1], "Ch ${it[1]}", it[2], it[3], it[4], it[5], it[6], it[7], it[8], it[9]) })
            }
            val since = 1_650_000_000_000L
            val library = Library(db, Extensions(db, TestHost.host, work.resolve("extensions")))
            Updates(db, { _, _ -> }, tick = 3_600_000).use { u ->
                suspend fun check() {
                    val got = u.list(since)
                    val mangas = library.routes.call("library.list")["mangas"]!!.jsonArray.map { it.jsonObject }
                    val chapters = db.run { c -> chapterRows(c, "${among("ch.manga_id")} AND ch.remote_date_upload > ?", idList(mangas.map { it["id"]!!.jsonPrimitive.long }), since) }
                    fun JsonObject.only(vararg keys: String) = JsonObject(filterKeys { it in keys })
                    assertEquals(
                        chapters.map { it.only("id", "mangaId", "name", "uploadDate", "isRead", "isBookmarked", "lastPageRead", "isDownloaded", "scanlator", "fetchedAt", "sourceOrder") },
                        got["chapters"]!!.jsonArray.map { it.jsonObject },
                    )
                    val listed = chapters.map { it["mangaId"]!!.jsonPrimitive.long }.toSet()
                    assertEquals(
                        mangas.filter { it["id"]!!.jsonPrimitive.long in listed }.map { it.only("id", "title", "thumbnailUrl", "inLibraryAt", "categories", "meta") }.sortedBy { it["id"]!!.jsonPrimitive.long },
                        got["mangas"]!!.jsonArray.map { it.jsonObject }.sortedBy { it["id"]!!.jsonPrimitive.long },
                    )
                    assertTrue(got["chapters"]!!.jsonArray.isNotEmpty())
                }
                check()
                // A write through the writer shows at once.
                db.run { c -> c.update("UPDATE chapter SET user_read = 1 WHERE manga_id = ?", a); c.update("UPDATE manga SET user_favorite_at = NULL WHERE id = ?", b) }
                check()
                assertEquals(setOf(a), u.list(since)["mangas"]!!.jsonArray.map { it.jsonObject["id"]!!.jsonPrimitive.long }.toSet())
                assertEquals(0, u.list(1_800_000_000_000L)["mangas"]!!.jsonArray.size)
            }
        }
    }

    /** The chapters are read in ranges of manga ids at once: they join in the order one query gives them, with a range or two empty. */
    @Test
    fun theUpdateListJoinsItsRangesInOrder() = runBlocking {
        val work = Files.createTempDirectory("update-list-ranges")
        Database(work.resolve("core.db")).use { db ->
            val mangas = (0 until 11).map { manga(db, "M$it", read = 0, unread = 3) }
            db.run { c ->
                c.update("UPDATE chapter SET remote_date_upload = 1700000300000, state_date_fetch = 1700000500100")
                c.update("UPDATE manga SET user_favorite_at = NULL WHERE id IN (?, ?)", mangas[3], mangas[4])
            }
            Updates(db, { _, _ -> }, tick = 3_600_000).use { u ->
                val got = u.list(1_650_000_000_000L)["chapters"]!!.jsonArray.map { it.jsonObject }
                val want = db.run { c -> chapterRows(c, "${among("ch.manga_id")} AND ch.remote_date_upload > ?", idList(mangas - setOf(mangas[3], mangas[4])), 1_650_000_000_000L) }
                assertEquals(27, got.size)
                assertEquals(want.map { it["id"] }, got.map { it["id"] })
                assertEquals(want.map { it["sourceOrder"] }, got.map { it["sourceOrder"] })
            }
        }
    }

    /** SQLite writes the chapters' JSON: a name or a scanlator with quotes, control characters, DEL, line separators or emoji reads back as it was stored. */
    @Test
    fun theUpdateListKeepsOddNamesAndScanlators() = runBlocking {
        val work = Files.createTempDirectory("update-list-odd")
        Database(work.resolve("core.db")).use { db ->
            val a = manga(db, "A", read = 0)
            val odd = listOf("say \"hi\"", "back\\slash", "tab\tnl\ncr\r", "\u0001\u0008\u000b\u000c\u001f", "del\u007f", "\u2028\u2029/ </script>", "日本語 \uD83D\uDE00", "")
            db.run { c ->
                c.batch("INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_date_upload, state_date_fetch, remote_scanlator, remote_order) VALUES (?, ?, ?, 1, 1700000300000, 1700000500100, ?, ?)",
                    odd.mapIndexed { i, s -> listOf(a, "/a/odd$i", s, if (i % 2 == 0) s else null, i) })
            }
            Updates(db, { _, _ -> }, tick = 3_600_000).use { u ->
                val chapters = u.list(1_650_000_000_000L)["chapters"]!!.jsonArray.map { it.jsonObject }
                assertEquals(odd, chapters.map { it["name"]!!.jsonPrimitive.content })
                assertEquals(odd.mapIndexed { i, s -> if (i % 2 == 0) JsonPrimitive(s) else JsonNull }, chapters.map { it["scanlator"]!! })
            }
        }
    }

    /** update.list reads through the reader connection: a chapter marked read by the route that does it shows in the next reply. */
    @Test
    fun theUpdateListSeesAChapterMarkedRead() = runBlocking {
        val work = Files.createTempDirectory("update-list-write")
        Database(work.resolve("core.db")).use { db ->
            val a = manga(db, "A", read = 0, unread = 1)
            val chapter = db.run { c ->
                c.update("UPDATE chapter SET remote_date_upload = 1700000300000, state_date_fetch = 1700000500100 WHERE manga_id = ?", a)
                c.query("SELECT id FROM chapter WHERE manga_id = ?", a) { it.getLong(1) }.single()
            }
            val library = Library(db, Extensions(db, TestHost.host, work.resolve("extensions")))
            Updates(db, { _, _ -> }, tick = 3_600_000).use { u ->
                suspend fun isRead() = u.list(1_650_000_000_000L)["chapters"]!!.jsonArray.single().jsonObject["isRead"]!!.jsonPrimitive.content
                assertEquals("false", isRead())
                library.routes.call("chapter.update", buildJsonObject { put("ids", JsonArray(listOf(JsonPrimitive(chapter)))); put("isRead", true) })
                assertEquals("true", isRead())
            }
        }
    }

    @Test
    fun aFailureKeepsItsSourceAndReasonAcrossARestartUntilTheNextRun() = runBlocking {
        Database(file).use { db ->
            val bad = manga(db, "Bad", source = 7)
            val gone = manga(db, "Gone", source = 9)
            // Skipped on purpose by the default filters: never refreshed, so never failed, though its source would throw.
            manga(db, "Unread", unread = 2, source = 7)
            manga(db, "Done", source = 8)
            val throwing = setOf(bad, gone)
            val names = mapOf(7L to "MangaDex (EN)")
            fun failedOf(s: JsonObject) = s["failed"]!!.jsonArray.map { it.jsonObject }.sortedBy { it["mangaId"]!!.jsonPrimitive.long }
            Updates(db, { id, _ -> if (id in throwing) throw ApiError(Kind.network, "The site answered HTTP 500.") }, tick = 3_600_000, sourceName = { names[it] }).use { u ->
                u.routes.call("update.start")
                val failed = failedOf(u.idle())
                assertEquals(listOf(bad, gone), failed.map { it["mangaId"]!!.jsonPrimitive.long }, "the skipped manga is never listed")
                assertEquals(listOf("Bad", "MangaDex (EN)", "network", "The site answered HTTP 500."),
                    listOf("title", "source", "kind", "message").map { failed[0][it]!!.jsonPrimitive.content })
                assertEquals("9", failed[1]["source"]!!.jsonPrimitive.content, "a source that is not installed shows its id")
            }
            // A restart keeps them; the next run replaces them with its own.
            Updates(db, { id, _ -> if (id == gone) throw ApiError(Kind.source, "Gone for good.") }, tick = 3_600_000).use { u ->
                assertEquals(listOf(bad, gone), failedOf(u.routes.call("update.status")).map { it["mangaId"]!!.jsonPrimitive.long })
                u.routes.call("update.start")
                assertEquals(listOf("Gone for good."), failedOf(u.idle()).map { it["message"]!!.jsonPrimitive.content })
            }
            Updates(db, { _, _ -> }, tick = 3_600_000).use { u ->
                assertEquals(1, failedOf(u.routes.call("update.status")).size)
                u.routes.call("update.start")
                assertEquals(0, failedOf(u.idle()).size, "a clean run clears them")
            }
            Updates(db, { _, _ -> }, tick = 3_600_000).use { u -> assertEquals(0, failedOf(u.routes.call("update.status")).size) }
        }
    }
}
