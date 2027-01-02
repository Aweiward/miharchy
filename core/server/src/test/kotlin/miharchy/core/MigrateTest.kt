package miharchy.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.nio.file.Files
import kotlin.io.path.createDirectories
import kotlin.io.path.exists
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlin.io.path.readText
import kotlin.io.path.writeText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class MigrateTest {
    private val work = Files.createTempDirectory("migrate")
    private val covers = work.resolve("covers").also { it.resolve("custom").createDirectories() }
    private val added = mutableListOf<Long>()
    private val deleted = mutableListOf<Long>()
    private var deleteFails: Exception? = null

    private data class Ch(val number: Double, val read: Boolean = false, val bookmark: Boolean = false, val page: Int = 0, val fetched: Long, val name: String = "$number")

    private val OLD = 1L
    private val NEW = 2L

    /**
     * The old manga (source 7, in the library) and a fresh target (source 8, not in it). Each side's chapters have their own
     * fetch dates, and the two sources cut the list differently.
     */
    private fun withManga(block: suspend (Database, Map<String, Route>) -> Unit) = runBlocking {
        Database(work.resolve("core.db")).use { db ->
            db.run { c ->
                c.update("INSERT INTO category (id, name, `order`) VALUES (1, 'Action', 1), (2, 'Favorites', 2), (3, 'Later', 3)")
                c.update("INSERT INTO manga (id, source_id, remote_url, remote_title, user_favorite_at, user_reader_flags, user_chapter_flags) VALUES (?, 7, '/old', 'Old', 1000, 5, 9)", OLD)
                c.update("INSERT INTO manga (id, source_id, remote_url, remote_title) VALUES (?, 8, '/new', 'New')", NEW)
                c.update("INSERT INTO manga_category (manga_id, category_id) VALUES (1, 1), (1, 2)")
                c.update("INSERT INTO manga_track (manga_id, tracker_id, remote_id, remote_url, title, last_chapter_read, total_chapters, status, score) VALUES (1, 1, 11, 'mal', 'T', 3, 0, 1, 8), (1, 2, 22, 'al', 'T', 3, 0, 1, 9)")
                for ((k, v) in mapOf("miharchy.readingMode" to "webtoon", "miharchy.chapterSort" to "number", "miharchy.excludedScanlators" to "[\"X\"]", "miharchy.notes" to "my note", "miharchy.checkDismissed" to "{}")) meta(c, OLD, k, v)
            }
            chapters(db, OLD, Ch(1.0, read = true, fetched = 101), Ch(2.0, read = true, fetched = 102), Ch(2.5, read = true, fetched = 125), Ch(3.0, page = 7, bookmark = true, fetched = 103), Ch(-1.0, read = true, bookmark = true, fetched = 109))
            chapters(db, NEW, Ch(1.0, fetched = 901), Ch(2.0, fetched = 902), Ch(3.0, fetched = 903), Ch(3.0, fetched = 904, name = "other group"), Ch(4.0, fetched = 905), Ch(-1.0, fetched = 909))
            covers.resolve("custom/$OLD").writeText("old cover")
            block(db, Migrate(db, covers, { added += it }, listOf(6, 8)) { ids -> deleteFails?.let { throw it }; deleted += ids }.routes)
        }
    }

    private fun meta(c: java.sql.Connection, owner: Long, key: String, value: String) =
        c.update("INSERT OR REPLACE INTO metas (scope, owner, key, value) VALUES ('manga', ?, ?, ?)", owner, key, value)

    private suspend fun chapters(db: Database, manga: Long, vararg chs: Ch) = db.run { c ->
        c.batch(
            "INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_order, state_date_fetch, user_read, user_bookmark, user_last_page_read) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            chs.mapIndexed { i, ch -> listOf(manga, "/$manga/$i", ch.name, ch.number, i, ch.fetched, if (ch.read) 1 else 0, if (ch.bookmark) 1 else 0, ch.page) },
        )
    }

    private suspend fun chaptersOf(db: Database, manga: Long) = db.run { c ->
        c.query("SELECT remote_chapter_number, user_read, user_bookmark, user_last_page_read, state_date_fetch, remote_name FROM chapter WHERE manga_id = ? ORDER BY id", manga) {
            Ch(it.getDouble(1), it.getInt(2) == 1, it.getInt(3) == 1, it.getInt(4), it.getLong(5), it.getString(6))
        }
    }

    private suspend fun favorite(db: Database, manga: Long) = db.run { c -> c.query("SELECT coalesce(user_favorite_at, 0) FROM manga WHERE id = ?", manga) { it.getLong(1) }.single() }
    private suspend fun categories(db: Database, manga: Long) = db.run { c -> c.query("SELECT category_id FROM manga_category WHERE manga_id = ? ORDER BY 1", manga) { it.getLong(1) } }
    private suspend fun tracks(db: Database, manga: Long) = db.run { c -> c.query("SELECT tracker_id, remote_id FROM manga_track WHERE manga_id = ? ORDER BY 1", manga) { it.getLong(1) to it.getLong(2) } }
    private suspend fun metas(db: Database, manga: Long) = db.run { c -> c.query("SELECT key, value FROM metas WHERE scope = 'manga' AND owner = ?", manga) { it.getString(1).removePrefix("miharchy.") to it.getString(2) }.toMap() }

    private suspend fun rows(db: Database) = db.run { c ->
        listOf("manga", "chapter", "manga_category", "manga_track", "metas").associateWith { t ->
            c.query("SELECT * FROM $t ORDER BY rowid") { r -> (1..r.metaData.columnCount).map { r.getString(it) } }
        }
    }

    private suspend fun everything(db: Database) = rows(db) to covers.resolve("custom").listDirectoryEntries().associate { it.name to it.readText() }.toSortedMap()

    private fun body(replace: Boolean = true, from: Long = OLD, to: Long = NEW, off: Set<String> = emptySet()) = buildJsonObject {
        put("fromId", from); put("toId", to); put("replace", replace)
        put("flags", buildJsonObject { for (f in listOf("chapters", "categories", "cover", "notes", "deleteDownloads")) put(f, f !in off) })
    }

    private fun JsonObject.n(k: String) = this[k]!!.jsonPrimitive.int

    private val carried = listOf(
        Ch(1.0, read = true, fetched = 101), Ch(2.0, read = true, fetched = 102),
        Ch(3.0, bookmark = true, page = 7, fetched = 103), Ch(3.0, bookmark = true, page = 7, fetched = 103, name = "other group"),
        // Not on the old source, so it is new: its own date, unread. One without a number matches nothing.
        Ch(4.0, fetched = 905), Ch(-1.0, fetched = 909),
    )
    private val fresh = listOf(Ch(1.0, fetched = 901), Ch(2.0, fetched = 902), Ch(3.0, fetched = 903), Ch(3.0, fetched = 904, name = "other group"), Ch(4.0, fetched = 905), Ch(-1.0, fetched = 909))

    @Test
    fun aMigrationCarriesEverythingAndTheOldMangaLeavesTheLibrary() = withManga { db, r ->
        db.run { c -> c.update("UPDATE chapter SET download_path = 'a.cbz' WHERE manga_id = 1 AND remote_order < 2"); c.update("INSERT INTO download_queue (chapter_id, position) SELECT id, 0 FROM chapter WHERE manga_id = 1 AND remote_order = 3") }
        val reply = r.call("manga.migrate", body())
        assertFalse(reply["merged"]!!.jsonPrimitive.boolean)
        assertEquals(listOf(2, 2, 6, 2), listOf("readCount", "bookmarkCount", "chapterCount", "deletedDownloadCount").map { reply.n(it) })
        assertNull(reply["warning"]!!.jsonPrimitive.contentOrNull)

        assertEquals(carried, chaptersOf(db, NEW), "chapters match by number, and a matched one keeps its fetch date")
        assertEquals(listOf(1L, 2L), categories(db, NEW))
        assertEquals(listOf(1L to 11L, 2L to 22L), tracks(db, NEW))
        assertEquals(mapOf("readingMode" to "webtoon", "chapterSort" to "number", "excludedScanlators" to "[\"X\"]", "notes" to "my note"), metas(db, NEW), "only what describes the reading goes along")
        assertEquals("old cover", covers.resolve("custom/$NEW").readText())
        assertEquals(1000L, favorite(db, NEW), "the date added")
        assertEquals(listOf(5, 9), db.run { c -> c.query("SELECT user_reader_flags, user_chapter_flags FROM manga WHERE id = 2") { listOf(it.getInt(1), it.getInt(2)) }.single() })
        assertEquals(0L, favorite(db, OLD))
        assertEquals(listOf(1L, 2L, 4L), deleted.sorted(), "the downloaded chapters and the queued one")
        assertEquals(listOf(NEW), added)
        assertEquals(setOf("1", "2"), covers.resolve("custom").listDirectoryEntries().map { it.name }.toSet(), "no temporary file stays")
    }

    @Test
    fun aDecimalChapterOfAnOldRestoreMatchesItsExactNumber() = withManga { db, r ->
        // A Float widened to a double is above its decimal (10.1, 2048.1) or under it (10.2, 1024.06).
        db.run { c -> c.update("DELETE FROM chapter") }
        val numbers = listOf("10.1", "10.2", "1024.06", "2048.1")
        chapters(db, OLD, *numbers.mapIndexed { i, n -> Ch(n.toFloat().toDouble(), read = true, bookmark = true, page = 12 + i, fetched = 101L + i) }.toTypedArray())
        chapters(db, NEW, *numbers.mapIndexed { i, n -> Ch(n.toDouble(), fetched = 901L + i) }.toTypedArray(), Ch(2048.2, fetched = 905))
        val reply = r.call("manga.migrate", body())
        assertEquals(listOf(4, 4), listOf(reply.n("readCount"), reply.n("bookmarkCount")))
        assertEquals(
            numbers.mapIndexed { i, n -> Ch(n.toDouble(), read = true, bookmark = true, page = 12 + i, fetched = 101L + i) } + Ch(2048.2, fetched = 905),
            chaptersOf(db, NEW),
        )
    }

    @Test
    fun theHighestReadChapterIsReadOnTheTargetWhenItsStoredNumberIsALittleLower() = withManga { db, r ->
        db.run { c -> c.update("DELETE FROM chapter") }
        chapters(db, OLD, Ch(10.2f.toDouble(), read = true, fetched = 101))
        chapters(db, NEW, Ch(10.1, fetched = 901), Ch(10.2, fetched = 902), Ch(10.3, fetched = 903))
        r.call("manga.migrate", body())
        assertEquals(listOf(true, true, false), chaptersOf(db, NEW).map { it.read })
    }

    @Test
    fun aCopyKeepsTheOldMangaAndIsAddedNow() = withManga { db, r ->
        val before = System.currentTimeMillis()
        r.call("manga.migrate", body(replace = false, off = setOf("deleteDownloads")))
        assertEquals(carried, chaptersOf(db, NEW))
        assertEquals(1000L, favorite(db, OLD))
        assertTrue(favorite(db, NEW) >= before)
        assertEquals(listOf(1L to 11L, 2L to 22L), tracks(db, OLD), "the old manga keeps its tracks")
        assertEquals("old cover", covers.resolve("custom/$OLD").readText())
    }

    @Test
    fun eachFlagOffLeavesOnlyItsOwnPartBehind() {
        for (flag in listOf("chapters", "categories", "cover", "notes", "deleteDownloads")) {
            Files.deleteIfExists(work.resolve("core.db")); Files.deleteIfExists(covers.resolve("custom/$NEW")); deleted.clear()
            withManga { db, r ->
                db.run { c -> c.update("UPDATE chapter SET download_path = 'a.cbz' WHERE manga_id = 1 AND remote_order = 0") }
                r.call("manga.migrate", body(off = setOf(flag)))
                assertEquals(if (flag == "chapters") fresh else carried, chaptersOf(db, NEW), flag)
                assertEquals(if (flag == "categories") emptyList() else listOf(1L, 2L), categories(db, NEW), flag)
                assertEquals(flag != "cover", covers.resolve("custom/$NEW").exists(), flag)
                assertEquals(if (flag == "notes") null else "my note", metas(db, NEW)["notes"], flag)
                assertEquals(if (flag == "deleteDownloads") emptyList() else listOf(1L), deleted, flag)
                assertEquals(2, tracks(db, NEW).size, "the tracks always go along")
                assertEquals("webtoon", metas(db, NEW)["readingMode"], "so does the reading mode")
            }
        }
    }

    @Test
    fun aTargetInTheLibraryKeepsItsOwnStateAndGainsWhatItLacks() = withManga { db, r ->
        db.run { c ->
            c.update("UPDATE manga SET user_favorite_at = 500, user_reader_flags = 1 WHERE id = 2")
            c.update("INSERT INTO manga_category (manga_id, category_id) VALUES (2, 3)")
            c.update("INSERT INTO manga_track (manga_id, tracker_id, remote_id, remote_url, title, last_chapter_read, total_chapters, status, score) VALUES (2, 2, 99, 'own', 'T', 1, 0, 1, 0)")
            meta(c, NEW, "miharchy.readingMode", "ltr"); meta(c, NEW, "miharchy.notes", "own note")
            c.update("UPDATE chapter SET user_read = 1, user_bookmark = 1, user_last_page_read = 9 WHERE manga_id = 2 AND remote_chapter_number >= 3")
            c.update("UPDATE chapter SET state_date_fetch = 50 WHERE manga_id = 2 AND remote_chapter_number = 1")
        }
        covers.resolve("custom/$NEW").writeText("own cover")
        val reply = r.call("manga.migrate", body())
        assertTrue(reply["merged"]!!.jsonPrimitive.boolean)
        assertEquals(listOf(2, 0), listOf(reply.n("readCount"), reply.n("bookmarkCount")))
        assertEquals(
            listOf(
                Ch(1.0, read = true, fetched = 50), Ch(2.0, read = true, fetched = 102),
                Ch(3.0, read = true, bookmark = true, page = 9, fetched = 103), Ch(3.0, read = true, bookmark = true, page = 9, fetched = 103, name = "other group"),
                Ch(4.0, read = true, bookmark = true, page = 9, fetched = 905),
            ),
            chaptersOf(db, NEW).filter { it.number >= 0 }, "read state only goes up, and a fetch date only goes back",
        )
        assertEquals(listOf(1L, 2L, 3L), categories(db, NEW))
        assertEquals(listOf(1L to 11L, 2L to 99L), tracks(db, NEW), "its own AniList record stays")
        assertEquals(mapOf("readingMode" to "ltr", "chapterSort" to "number", "excludedScanlators" to "[\"X\"]", "notes" to "own note"), metas(db, NEW))
        assertEquals("own cover", covers.resolve("custom/$NEW").readText())
        assertEquals(500L, favorite(db, NEW))
        assertEquals(0L, favorite(db, OLD))
        assertEquals(emptyList(), added)
    }

    @Test
    fun aTrackerTiedToItsOwnSourceStaysBehind() {
        for (merge in listOf(false, true)) {
            Files.deleteIfExists(work.resolve("core.db"))
            withManga { db, r ->
                db.run { c ->
                    c.update("INSERT INTO manga_track (manga_id, tracker_id, remote_id, remote_url, title, last_chapter_read, total_chapters, status, score) VALUES (1, 6, 42, 'http://komga.local/series/42', 'T', 3, 0, 1, 0)")
                    if (merge) c.update("UPDATE manga SET user_favorite_at = 500 WHERE id = 2")
                }
                r.call("manga.migrate", body(replace = false))
                assertEquals(listOf(1L to 11L, 2L to 22L), tracks(db, NEW), "the old series is not the target's, on any source")
                assertEquals(3, tracks(db, OLD).size, "the old manga keeps its own")
                db.run { c -> c.update("INSERT INTO manga_track (manga_id, tracker_id, remote_id, remote_url, title, last_chapter_read, total_chapters, status, score) VALUES (2, 6, 77, 'http://komga.local/series/77', 'T', 1, 0, 1, 0)") }
                r.call("manga.migrate", body(replace = false))
                assertEquals(listOf(1L to 11L, 2L to 22L, 6L to 77L), tracks(db, NEW), "the target's own series stays")
            }
        }
    }

    @Test
    fun aMergeFillsInMissingNotesAndCover() = withManga { db, r ->
        db.run { c -> c.update("UPDATE manga SET user_favorite_at = 500 WHERE id = 2"); meta(c, NEW, "miharchy.notes", " ") }
        r.call("manga.migrate", body())
        assertEquals("my note", metas(db, NEW)["notes"])
        assertEquals("old cover", covers.resolve("custom/$NEW").readText())
    }

    @Test
    fun aFailureInTheMiddleChangesNothing() = withManga { db, r ->
        // The old manga's leaving is the last write, so everything else is already in the transaction.
        db.run { c -> c.update("CREATE TRIGGER stop BEFORE UPDATE OF user_favorite_at ON manga WHEN NEW.user_favorite_at IS NULL BEGIN SELECT RAISE(ABORT, 'stop'); END") }
        val before = everything(db)
        try { r.call("manga.migrate", body()); kotlin.test.fail("the trigger stops it") } catch (e: java.sql.SQLException) { assertTrue("stop" in e.message!!) }
        assertEquals(before, everything(db))
        assertEquals(emptyList(), deleted)
        assertEquals(emptyList(), added)
    }

    @Test
    fun aCoverThatCannotBePutInPlaceIsAWarningAndTheMigrationStands() = withManga { db, r ->
        // A folder with a file in it: the rename onto it fails.
        covers.resolve("custom/$NEW").createDirectories().resolve("x").writeText("x")
        db.run { c -> c.update("UPDATE chapter SET download_path = 'a.cbz' WHERE manga_id = 1 AND remote_order = 0") }
        val reply = r.call("manga.migrate", body())
        assertTrue(reply["warning"]!!.jsonPrimitive.content.startsWith("The custom cover was not copied: "))
        assertEquals(1, reply.n("deletedDownloadCount"), "the downloads still go")
        assertEquals(carried, chaptersOf(db, NEW))
        assertEquals("old cover", covers.resolve("custom/$OLD").readText())
        assertEquals(listOf("$OLD", "$NEW"), covers.resolve("custom").listDirectoryEntries().map { it.name }.sorted(), "no temporary file stays")
    }

    @Test
    fun aCommitThatFailsLeavesTheTargetsCover() = withManga { db, r ->
        covers.resolve("custom/$NEW").writeText("own cover")
        covers.resolve("$NEW-custom111-w512").writeText("its grid file")
        // A reference SQLite checks at the commit alone.
        db.run { c ->
            c.update("CREATE TABLE late (manga_id INTEGER REFERENCES manga (id) DEFERRABLE INITIALLY DEFERRED)")
            c.update("CREATE TRIGGER late AFTER UPDATE OF user_favorite_at ON manga BEGIN INSERT INTO late VALUES (999); END")
        }
        val before = everything(db)
        try { r.call("manga.migrate", body()); kotlin.test.fail("the commit fails") } catch (e: java.sql.SQLException) { assertTrue("FOREIGN KEY" in e.message!!, e.message) }
        assertEquals(before, everything(db))
        assertTrue(covers.resolve("$NEW-custom111-w512").exists())
        assertEquals(emptyList(), added)
    }

    @Test
    fun aNewCustomCoverDropsTheSmallerFilesOfTheOneItReplaces() = withManga { _, r ->
        covers.resolve("custom/$NEW").writeText("own cover")
        for (f in listOf("$NEW-custom111-w512", "$NEW-custom111-w1024", "$NEW-0123456789abcdef", "$OLD-custom222-w512")) covers.resolve(f).writeText("x")
        r.call("manga.migrate", body())
        assertEquals("old cover", covers.resolve("custom/$NEW").readText())
        assertEquals(listOf("$OLD-custom222-w512", "$NEW-0123456789abcdef", "custom"), covers.listDirectoryEntries().map { it.name }.sorted())
    }

    @Test
    fun aDownloadThatStaysIsAWarningAndTheMigrationStands() = withManga { db, r ->
        db.run { c -> c.update("UPDATE chapter SET download_path = 'a.cbz' WHERE manga_id = 1 AND remote_order = 0") }
        deleteFails = ApiError(Kind.invalid, "The downloads are moving.")
        val reply = r.call("manga.migrate", body())
        assertEquals("The old downloads were not deleted: The downloads are moving.", reply["warning"]!!.jsonPrimitive.content)
        assertEquals(0, reply.n("deletedDownloadCount"))
        assertEquals(0L, favorite(db, OLD))
        assertEquals(carried, chaptersOf(db, NEW))
    }

    @Test
    fun aRequestThatMakesNoSenseIsRefused() = withManga { db, r ->
        val before = everything(db)
        r.expect(Kind.invalid, "manga.migrate", body(to = OLD))
        r.expect(Kind.notFound, "manga.migrate", body(to = 99))
        r.expect(Kind.notFound, "manga.migrate", body(from = 99))
        r.expect(Kind.invalid, "manga.migrate", JsonObject(body() - "flags"))
        r.expect(Kind.invalid, "manga.migrate", JsonObject(body() + ("replace" to JsonPrimitive("yes"))))
        // A target core never fetched would lose the read state.
        db.run { c -> c.update("INSERT INTO manga (id, source_id, remote_url, remote_title) VALUES (3, 8, '/empty', 'Empty')") }
        r.expect(Kind.invalid, "manga.migrate", body(to = 3))
        db.run { c -> c.update("DELETE FROM manga WHERE id = 3") }
        assertEquals(before, everything(db))
    }
}
