package miharchy.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import java.nio.file.Files
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals

/** `stats.get` (#451) against a hand count of a seeded core. */
class StatsTest {
    private val work = Files.createTempDirectory("stats")
    private val db = Database(work.resolve("core.db"))
    // Tracker 2 scores on 100 points, as `tenPoint` maps them.
    private val routes = Library(db, Extensions(db, TestHost.host, work.resolve("extensions")), tenPoint = { id, s -> if (id == 2L) s / 10 else s }).routes

    @AfterTest
    fun close() = db.close()

    private fun manga(c: java.sql.Connection, id: Long, inLibrary: Boolean, status: Int) =
        c.update("INSERT INTO manga (id, source_id, remote_url, remote_title, remote_status, user_favorite_at) VALUES (?, 0, ?, ?, ?, ?)", id, "/m/$id", "M$id", status, if (inLibrary) 1L else null)

    private fun chapter(c: java.sql.Connection, id: Long, manga: Long, read: Boolean, disk: Boolean = false, duration: Long? = null) {
        c.update(
            "INSERT INTO chapter (id, manga_id, remote_url, remote_name, remote_chapter_number, remote_order, user_read, state_date_fetch, download_path) VALUES (?, ?, ?, 'c', 1, 0, ?, 0, ?)",
            id, manga, "/c/$id", if (read) 1 else 0, if (disk) "d/$id.cbz" else null,
        )
        if (duration != null) c.update("INSERT INTO history (manga_id, chapter_id, read_at, read_duration) VALUES (?, ?, 1, ?)", manga, id, duration)
    }

    private fun track(c: java.sql.Connection, manga: Long, tracker: Long, score: Double) = c.update(
        "INSERT INTO manga_track (manga_id, tracker_id, remote_id, remote_url, title, last_chapter_read, total_chapters, status, score) VALUES (?, ?, 1, '', '', 0, 0, 1, ?)",
        manga, tracker, score,
    )

    private fun stats(): JsonObject = runBlocking { routes.call("stats.get") }
    private fun JsonObject.l(k: String) = this[k]!!.jsonPrimitive.long

    @Test
    fun theNumbersMatchAHandCount() {
        runBlocking {
            db.run { c ->
                // Completed, all read; its unscored tracker 2 track stays out of its mean: 8, not 4.
                manga(c, 1, true, 2)
                chapter(c, 11, 1, read = true, duration = 60_000)
                chapter(c, 12, 1, read = true, disk = true, duration = 120_000)
                track(c, 1, 1, 8.0); track(c, 1, 2, 0.0)
                // Completed with an unread chapter: not completed. Mean (60 / 10 + 9) / 2 = 7.5.
                manga(c, 2, true, 2)
                chapter(c, 21, 2, read = true, duration = 0)
                chapter(c, 22, 2, read = false, disk = true)
                track(c, 2, 2, 60.0); track(c, 2, 1, 9.0)
                // Ongoing, no chapters: tracked but unscored.
                manga(c, 3, true, 1)
                track(c, 3, 1, 0.0)
                // Completed with no chapters has no unread one: completed, as in Mihon.
                manga(c, 4, true, 2)
                // Outside the library: only its read time counts.
                manga(c, 5, false, 2)
                chapter(c, 51, 5, read = true, disk = true, duration = 300_000)
                track(c, 5, 1, 10.0)
            }
        }
        val s = stats()
        assertEquals(listOf(4L, 2L, 3L, 2L, 3L, 480_000L), listOf("libraryCount", "completedCount", "readCount", "downloadCount", "trackedCount", "readDuration").map { s.l(it) })
        assertEquals((8.0 + 7.5) / 2, s["meanScore"]!!.jsonPrimitive.double, 1e-9)
    }

    @Test
    fun anEmptyCoreIsAllZeroWithNoMeanScore() {
        val s = stats()
        assertEquals(listOf(0L, 0L, 0L, 0L, 0L, 0L), listOf("libraryCount", "completedCount", "readCount", "downloadCount", "trackedCount", "readDuration").map { s.l(it) })
        assertEquals(JsonNull, s["meanScore"])
    }

    @Test
    fun onlyUnscoredTracksGiveNoMeanScore() {
        runBlocking {
            db.run { c ->
                manga(c, 1, true, 1)
                chapter(c, 11, 1, read = false)
                track(c, 1, 1, 0.0); track(c, 1, 2, 0.0)
            }
        }
        val s = stats()
        assertEquals(1L, s.l("trackedCount"))
        assertEquals(0L, s.l("readCount"))
        assertEquals(JsonNull, s["meanScore"])
    }
}
