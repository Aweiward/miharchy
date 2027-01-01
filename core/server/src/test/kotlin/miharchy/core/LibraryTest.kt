package miharchy.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class LibraryTest {
    private val work = Files.createTempDirectory("library")
    private val file = work.resolve("core.db")

    private fun library(db: Database) = Library(db, Extensions(db, TestHost.host, work.resolve("extensions")), work.resolve("covers")).routes
    private fun obj(vararg pairs: Pair<String, Any>) = buildJsonObject {
        for ((k, v) in pairs) put(k, json(v))
    }
    private fun json(v: Any): JsonElement = when (v) {
        is JsonElement -> v
        is Boolean -> JsonPrimitive(v)
        is Number -> JsonPrimitive(v)
        is List<*> -> JsonArray(v.map { json(it!!) })
        else -> JsonPrimitive(v.toString())
    }
    private fun JsonObject.ids(k: String) = this[k]!!.jsonArray.map { it.jsonPrimitive.long }
    private fun JsonElement.o() = jsonObject
    private fun JsonObject.l(k: String) = this[k]!!.jsonPrimitive.long

    /** Two manga with [chapters] chapters each, the way a listing and a refresh leave them. */
    private suspend fun seed(db: Database, chapters: Int = 3): List<Long> = db.run { c ->
        (1..2).map { n ->
            val id = c.query("INSERT INTO manga (source_id, remote_url, remote_title, remote_cover) VALUES (7, ?, ?, 'https://x/c.png') RETURNING id", "/m/$n", "Manga $n") { it.getLong(1) }.single()
            c.batch("INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_date_upload, remote_order, state_date_fetch) VALUES (?, ?, ?, ?, ?, ?, ?)",
                (0 until chapters).map { i -> listOf(id, "/m/$n/c/$i", "Ch. ${chapters - i}", (chapters - i).toDouble(), 1_690_000_000_000L, i, 1_700_000_100_000L) })
            id
        }
    }

    @Test
    fun theSearchTextsCarryDescriptionNotesAndTheUpdateEstimateOfLibraryManga() = runBlocking {
        Database(file).use { db ->
            val (a, b) = seed(db)
            val r = library(db)
            r.call("manga.update", obj("ids" to listOf(a), "inLibrary" to true))
            db.run { c ->
                c.update("UPDATE manga SET remote_description = 'A dark tale.', state_chapter_next_update = 5000, state_chapter_fetch_interval = -7 WHERE id = ?", a)
                c.update("INSERT INTO metas (scope, owner, key, value) VALUES ('manga', ?, ?, 'mine')", a, miharchy.sync.NOTES_KEY)
            }
            val texts = r.call("library.texts")["mangas"]!!.jsonArray.map { it.o() }
            assertEquals(listOf(a), texts.map { it.l("id") }, "$b is not in the library")
            assertEquals(JsonPrimitive("A dark tale."), texts[0]["description"])
            assertEquals(JsonPrimitive("mine"), texts[0]["notes"])
            assertEquals(JsonPrimitive(5000L), texts[0]["nextUpdate"])
            assertEquals(JsonPrimitive(-7), texts[0]["fetchInterval"])
        }
    }

    @Test
    fun aGridCoverOnDiskIsListedByItsPath() = runBlocking {
        Database(file).use { db ->
            val (a, b) = seed(db)
            val r = library(db)
            r.call("manga.update", obj("ids" to listOf(a, b), "inLibrary" to true))
            val hash = java.security.MessageDigest.getInstance("SHA-1").digest("https://x/c.png".toByteArray()).joinToString("") { "%02x".format(it) }.take(16)
            val grid = Files.createDirectories(work.resolve("covers")).resolve("$a-$hash-w512")
            Files.write(work.resolve("covers/$b-$hash"), byteArrayOf(1))
            suspend fun coverFiles() = r.call("library.list")["mangas"]!!.jsonArray.associate { it.o().l("id") to it.o()["coverFile"] }
            assertEquals(JsonNull, coverFiles()[a], "no grid file yet")
            Files.write(grid, byteArrayOf(1))
            val files = coverFiles()
            assertEquals(JsonPrimitive(grid.toString()), files[a], "a grid file made after the last list is in the next one, with no write to the database")
            assertEquals(JsonNull, files[b], "an original alone goes through core, which makes the grid file")
        }
    }

    @Test
    fun theLibraryListMatchesTheDatabaseAfterEveryWrite() = runBlocking {
        Database(file).use { db ->
            val (a, b) = seed(db, chapters = 6)
            val r = library(db)
            val random = java.util.Random(366)
            val chapters = db.run { c -> c.query("SELECT id FROM chapter") { it.getLong(1) } }
            val writes: List<suspend () -> Unit> = listOf(
                { r.call("manga.update", obj("ids" to listOf(listOf(a, b)[random.nextInt(2)]), "inLibrary" to random.nextBoolean())) },
                { r.call("chapter.update", obj("ids" to listOf(chapters[random.nextInt(chapters.size)]), "isRead" to random.nextBoolean())) },
                { r.call("chapter.update", obj("ids" to listOf(chapters[random.nextInt(chapters.size)]), "isBookmarked" to random.nextBoolean())) },
                { r.call("chapter.update", obj("ids" to listOf(chapters[random.nextInt(chapters.size)]), "lastPageRead" to random.nextInt(9))) },
                { r.call("category.create", obj("name" to "C${random.nextInt(1_000_000)}")) },
                { r.call("meta.set", obj("metas" to listOf(obj("scope" to "manga", "owner" to a, "key" to "k", "value" to "${random.nextInt()}")))) },
                // Downloads, Updates and Trackers write without Library's routes.
                { db.run { c -> c.update("UPDATE chapter SET download_path = ? WHERE id = ?", if (random.nextBoolean()) "d/x.cbz" else null, chapters[random.nextInt(chapters.size)]) } },
                { db.run { c -> c.update("UPDATE chapter SET remote_date_upload = ? WHERE id = ?", random.nextLong(), chapters[random.nextInt(chapters.size)]) } },
                { db.run { c -> c.update("INSERT INTO manga_track (manga_id, tracker_id, remote_id, remote_url, title, last_chapter_read, total_chapters, status, score) VALUES (?, ?, 1, '', '', 0, 0, 0, 0)", b, random.nextInt()) } },
            )
            repeat(200) { step ->
                writes[random.nextInt(writes.size)]()
                assertEquals(library(db).call("library.list"), r.call("library.list"), "step $step")
            }
        }
    }

    @Test
    fun theLibraryAndCategoriesSurviveARestart() = runBlocking {
        val (a, b) = Database(file).use { db ->
            val r = library(db)
            val (a, b) = seed(db)
            assertEquals(0, r.call("library.list")["mangas"]!!.jsonArray.size, "listed manga are not in the library")

            val added = r.call("manga.update", obj("ids" to listOf(a, b), "inLibrary" to true))["mangas"]!!.jsonArray
            assertEquals(listOf("true", "true"), added.map { it.o()["inLibrary"].toString() })

            // Categories: names are checked, ids are never reused, and Default stays.
            val drama = r.call("category.create", obj("name" to " Drama "))["category"]!!.o()
            assertEquals("\"Drama\"", drama["name"].toString())
            r.expect(Kind.invalid, "category.create", obj("name" to "drama"))
            r.expect(Kind.invalid, "category.create", obj("name" to "Default"))
            val action = r.call("category.create", obj("name" to "Action"))["category"]!!.o().l("id")
            val temp = r.call("category.create", obj("name" to "Temp"))["category"]!!.o().l("id")
            r.call("meta.set", obj("metas" to listOf(obj("scope" to "category", "owner" to temp, "key" to "miharchy.keepDownloads", "value" to "true"))))
            r.call("category.delete", obj("id" to temp))
            val fresh = r.call("category.create", obj("name" to "Fresh"))["category"]!!.o()
            assertTrue(fresh.l("id") > temp, "a deleted id is not reused")
            assertEquals("[]", fresh["meta"].toString(), "the deleted category's metas went with it")
            r.expect(Kind.invalid, "category.delete", obj("id" to 0))
            r.expect(Kind.invalid, "category.update", obj("id" to 0, "name" to "Mine"))
            r.call("category.update", obj("id" to action, "name" to "Battle", "includeInUpdate" to "EXCLUDE"))
            r.expect(Kind.invalid, "category.update", obj("id" to action, "includeInDownload" to "MAYBE"))
            val order = r.call("category.reorder", obj("id" to fresh.l("id"), "position" to 1))["categories"]!!.jsonArray.map { it.o()["name"]!!.jsonPrimitive.content }
            assertEquals(listOf("Default", "Fresh", "Drama", "Battle"), order)

            r.call("manga.update", obj("ids" to listOf(a), "addToCategories" to listOf(drama.l("id"), action)))
            val moved = r.call("manga.update", obj("ids" to listOf(a), "removeFromCategories" to listOf(action)))["mangas"]!!.jsonArray.single().o()
            assertEquals(listOf(drama.l("id")), moved.ids("categories"))
            r.expect(Kind.notFound, "manga.update", obj("ids" to listOf(a), "addToCategories" to listOf(999)))
            r.call("manga.update", obj("ids" to listOf(b), "inLibrary" to false))
            a to b
        }
        Database(file).use { db ->
            val r = library(db)
            val list = r.call("library.list")
            val manga = list["mangas"]!!.jsonArray.single().o()
            assertEquals(a, manga.l("id"))
            assertEquals(listOf("Default", "Fresh", "Drama", "Battle"), list["categories"]!!.jsonArray.map { it.o()["name"]!!.jsonPrimitive.content })
            assertEquals("\"EXCLUDE\"", list["categories"]!!.jsonArray.single { it.o()["name"].toString() == "\"Battle\"" }.o()["includeInUpdate"].toString())
            assertEquals(listOf(list["categories"]!!.jsonArray.single { it.o()["name"].toString() == "\"Drama\"" }.o().l("id")), manga.ids("categories"))
            assertEquals(3, manga["chapterCount"]!!.jsonPrimitive.content.toInt())
            assertEquals(3, manga["unreadCount"]!!.jsonPrimitive.content.toInt())
            // Suwayomi's units: inLibraryAt and fetchedAt in seconds, uploadDate in milliseconds.
            assertTrue(manga.l("inLibraryAt") in 1_700_000_000L..9_999_999_999L)
            assertEquals("1700000100", manga["latestFetchedChapter"]!!.o()["fetchedAt"].toString())
            assertEquals("1690000000000", manga["latestUploadedChapter"]!!.o()["uploadDate"].toString())
            assertEquals("null", manga["lastReadChapter"].toString())
            assertTrue(b !in list["mangas"]!!.jsonArray.map { it.o().l("id") })
        }
    }

    @Test
    fun eachMangaListsItsTracksOnTheTenPointScale() = runBlocking {
        Database(file).use { db ->
            val (a, b) = seed(db)
            // Tracker 2 keeps 100 points, as AniList does; the rest are already on 10.
            val r = Library(db, Extensions(db, TestHost.host, work.resolve("extensions")), tenPoint = { id, s -> if (id == 2L) s / 10 else s }).routes
            r.call("manga.update", obj("ids" to listOf(a, b), "inLibrary" to true))
            db.run { c ->
                for ((tracker, score) in listOf(1L to 8.0, 2L to 70.0)) {
                    c.update("INSERT INTO manga_track (manga_id, tracker_id, remote_id, remote_url, title, last_chapter_read, total_chapters, status, score) VALUES (?, ?, 1, '', '', 0, 0, 0, ?)", a, tracker, score)
                }
            }
            val tracks = r.call("library.list")["mangas"]!!.jsonArray.associate { it.o().l("id") to it.o()["tracks"].toString() }
            assertEquals("""[{"trackerId":1,"score":8.0},{"trackerId":2,"score":7.0}]""", tracks[a])
            assertEquals("[]", tracks[b], "a manga with no track lists none")
        }
    }

    @Test
    fun readDurationAddsUpAndTouchesNothingElse() = runBlocking {
        Database(file).use { db ->
            val r = library(db)
            seed(db)
            suspend fun row(id: Long) = db.run { c ->
                c.query("SELECT read_at, read_duration FROM history WHERE chapter_id = ?", id) { it.getObject(1)?.toString()?.toLong() to it.getLong(2) }.singleOrNull()
            }
            suspend fun total() = r.call("stats.get").l("readDuration")
            r.call("chapter.update", obj("ids" to listOf(2), "isRead" to true, "lastPageRead" to 5, "readDurationDelta" to 1500))
            db.run { c -> c.update("UPDATE history SET read_at = 1000 WHERE chapter_id = 2") }
            assertEquals(1500, total())

            // An id named twice still adds the time once.
            val ch = r.call("chapter.update", obj("ids" to listOf(2, 2), "readDurationDelta" to 2500))["chapters"]!!.jsonArray.single().o()
            assertEquals(1000L to 4000L, row(2), "the time adds up and read_at stays")
            assertEquals(listOf("true", "5"), listOf("isRead", "lastPageRead").map { ch[it].toString() })
            assertEquals(4000, total())
            r.call("chapter.update", obj("ids" to listOf(2), "readDurationDelta" to 0))
            assertEquals(1000L to 4000L, row(2))
            r.call("chapter.update", obj("ids" to listOf(2), "lastPageRead" to 6))
            assertEquals(4000, row(2)!!.second, "a save with no time keeps the time")

            r.call("chapter.update", obj("ids" to listOf(3), "readDurationDelta" to 0))
            assertEquals(null, row(3), "no time makes no history")

            // Mihon's history.sq upsert: a chapter with no row gets one, read now.
            val before = System.currentTimeMillis()
            r.call("chapter.update", obj("ids" to listOf(4), "readDurationDelta" to 700))
            val fresh = row(4)!!
            assertEquals(700, fresh.second)
            assertTrue(fresh.first!! in before..System.currentTimeMillis())
            assertEquals(4700, total())

            // A bad value is refused before anything is written, the page beside it included.
            val kept = row(2)
            for (bad in listOf(JsonPrimitive(-1), JsonPrimitive(1.5), JsonPrimitive("5"), JsonPrimitive(true), JsonNull, JsonArray(emptyList()))) {
                r.expect(Kind.invalid, "chapter.update", JsonObject(obj("ids" to listOf(2), "lastPageRead" to 1) + ("readDurationDelta" to bad)))
            }
            r.expect(Kind.notFound, "chapter.update", obj("ids" to listOf(2, 999), "readDurationDelta" to 50))
            assertEquals(kept, row(2))
            assertEquals("6", r.call("chapter.update", obj("ids" to listOf(2), "isBookmarked" to false))["chapters"]!!.jsonArray.single().o()["lastPageRead"].toString())
            assertEquals(4700, total())
        }
    }

    @Test
    fun readingProgressFeedsHistory() = runBlocking {
        Database(file).use { db ->
            val r = library(db)
            val (a, b) = seed(db)
            val chapters = r.call("chapter.update", obj("ids" to listOf(1, 2, 3), "isRead" to true))["chapters"]!!.jsonArray
            assertEquals(listOf("true", "true", "true"), chapters.map { it.o()["isRead"].toString() })
            assertEquals(0, r.call("history.list")["chapters"]!!.jsonArray.size, "marking read is not reading")

            r.call("chapter.update", obj("ids" to listOf(2), "lastPageRead" to 5))
            Thread.sleep(5)
            val saved = r.call("chapter.update", obj("ids" to listOf(4), "lastPageRead" to 2, "isBookmarked" to true))["chapters"]!!.jsonArray.single().o()
            assertEquals("true", saved["isBookmarked"].toString())
            assertTrue(saved.l("lastReadAt") > 1_700_000_000L, "lastReadAt is in seconds")
            // Mark-unread resets the page, which is not reading.
            r.call("chapter.update", obj("ids" to listOf(3), "isRead" to false, "lastPageRead" to 0))
            r.expect(Kind.notFound, "chapter.update", obj("ids" to listOf(999), "isRead" to true))
            r.expect(Kind.invalid, "chapter.update", obj("ids" to listOf(1), "lastPageRead" to -1))

            val history = r.call("history.list")
            val rows = history["chapters"]!!.jsonArray.map { it.o() }
            assertEquals(listOf(4L, 2L), rows.map { it.l("id") }, "the newest read first")
            assertEquals(b, rows[0]["manga"]!!.o().l("id"))
            assertEquals("false", rows[0]["manga"]!!.o()["inLibrary"].toString(), "History keeps manga outside the library")
            assertEquals(listOf(2L), r.call("history.list", obj("readOnly" to true))["chapters"]!!.jsonArray.map { it.o().l("id") })
            val first = r.call("history.list", obj("limit" to 1))
            assertEquals("true", first["hasNextPage"].toString())
            assertEquals(listOf(2L), r.call("history.list", obj("limit" to 1, "offset" to 1))["chapters"]!!.jsonArray.map { it.o().l("id") })

            // Metas: global, manga and category, set in one call, read by key and owner, deleted for many manga.
            r.call("meta.set", obj("metas" to listOf(
                obj("scope" to "global", "key" to "miharchy.historyClearedAt", "value" to "1700000000"),
                obj("scope" to "manga", "owner" to a, "key" to "miharchy.notes", "value" to "good"),
                obj("scope" to "manga", "owner" to b, "key" to "miharchy.notes", "value" to "bad"),
            )))
            r.expect(Kind.notFound, "meta.set", obj("metas" to listOf(obj("scope" to "manga", "owner" to 999, "key" to "k", "value" to "v"))))
            r.expect(Kind.invalid, "meta.set", obj("metas" to listOf(obj("scope" to "global", "key" to "miharchy.downloadsPath", "value" to "/elsewhere"))))
            assertEquals("\"1700000000\"", r.call("meta.get", obj("scope" to "global", "keys" to listOf("miharchy.historyClearedAt")))["metas"]!!.jsonArray.single().o()["value"].toString())
            assertEquals(2, r.call("meta.get", obj("scope" to "manga", "keys" to listOf("miharchy.notes")))["metas"]!!.jsonArray.size)
            // A manga's choices load with the global ones in one call, in query order.
            val both = r.call("meta.get", obj("queries" to listOf(
                obj("scope" to "global", "keys" to listOf("miharchy.historyClearedAt", "miharchy.notes")),
                obj("scope" to "manga", "owners" to listOf(a), "keys" to listOf("miharchy.notes")),
            )))["metas"]!!.jsonArray.map { it.o()["scope"]!!.jsonPrimitive.content + ":" + it.o()["value"]!!.jsonPrimitive.content }
            assertEquals(listOf("global:1700000000", "manga:good"), both)
            assertEquals("2", r.call("meta.delete", obj("scope" to "manga", "owners" to listOf(a, b), "keys" to listOf("miharchy.notes")))["deleted"].toString())
            r.expect(Kind.invalid, "meta.get", obj("scope" to "chapter"))

            // A whole library's chapters in one call, past SQLite's limit of 32,766 parameters.
            val many = db.run { c ->
                c.batch("INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_order, state_date_fetch) VALUES (?, ?, ?, 1, ?, 0)",
                    (0 until 40_000).map { listOf(a, "/bulk/$it", "Bulk $it", 100 + it) })
                c.query("SELECT id FROM chapter WHERE manga_id = ?", a) { it.getLong(1) }
            }
            assertEquals(many.size, r.call("chapter.update", obj("ids" to many, "isRead" to true))["chapters"]!!.jsonArray.size)
        }
    }

    @Test
    fun upcomingListsPublishingMangaFromTodayByLocalDayAndCountsTheRest() = runBlocking {
        Database(file).use { db ->
            val zone = java.time.ZoneId.of("America/New_York")
            // 23:30 local is already the next day in UTC: days must follow the local date, not UTC's.
            val now = java.time.ZonedDateTime.of(2026, 12, 11, 23, 30, 0, 0, zone)
            fun at(day: Int, hour: Int) = now.toLocalDate().plusDays(day.toLong()).atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()
            val library = Library(db, Extensions(db, TestHost.host, work.resolve("extensions")), work.resolve("covers"))
            val ids = db.run { c ->
                // title, status (1 ONGOING, 2 COMPLETED, 4 PUBLISHING_FINISHED), next update, in the library
                listOf(
                    listOf("Tomorrow late", 1, at(1, 23), true),
                    listOf("Today start", 4, at(0, 0), true),
                    listOf("Yesterday", 1, at(-1, 23), true),
                    listOf("No estimate", 1, null, true),
                    listOf("Never calculated", 1, 0L, true),
                    listOf("Completed", 2, at(2, 12), true),
                    listOf("Not in library", 1, at(1, 12), false),
                    listOf("Also tomorrow", 1, at(1, 1), true),
                ).map { (title, status, next, fav) ->
                    c.query("INSERT INTO manga (source_id, remote_url, remote_title, remote_status, state_chapter_next_update, user_favorite_at) VALUES (7, ?, ?, ?, ?, ?) RETURNING id",
                        "/u/$title", title, status, next, if (fav == true) 1L else null) { it.getLong(1) }.single()
                }
            }
            val reply = db.read { c -> library.upcoming(c, now) }
            val mangas = reply["mangas"]!!.jsonArray.map { it.o() }
            assertEquals(listOf("Today start", "Also tomorrow", "Tomorrow late"), mangas.map { it["title"]!!.jsonPrimitive.content }, "soonest first, past due and finished left out")
            assertEquals(listOf("2026-12-11", "2026-12-12", "2026-12-12"), mangas.map { it["day"]!!.jsonPrimitive.content })
            assertEquals(listOf(ids[1], ids[7], ids[0]), mangas.map { it.l("id") })
            assertEquals(at(1, 1), mangas[1].l("nextUpdate"))
            assertEquals(4, reply.l("leftOutCount"), "yesterday, no estimate, never calculated and completed; not the manga outside the library")
            assertEquals(setOf("mangas", "leftOutCount"), library.routes.call("upcoming.list").keys, "the route answers on the real clock")
        }
    }
}
