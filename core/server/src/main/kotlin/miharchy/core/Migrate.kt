package miharchy.core

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import miharchy.sync.NOTES_KEY
import java.io.IOException
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.sql.Connection

/** What the reader and the chapter list keep per manga: Mihon's viewerFlags, chapterFlags and excluded scanlators. */
private const val VIEW_KEYS = "(key = 'miharchy.readingMode' OR key = 'miharchy.excludedScanlators' OR key GLOB 'miharchy.chapter*')"

/**
 * A chapter's number as both sides of a match compare it. Older restores stored Mihon's Float widened to a double (10.1
 * as 10.100000381469727). Three places undo that up to chapter 8191; four stop doing so at 1024.
 */
private const val NUMBER = "round(remote_chapter_number, 3)"

/**
 * Moves or copies a library manga's state onto another manga, as Mihon's `MigrateMangaUseCase` (v0.21.3) does, in one
 * transaction. A target already in the library keeps its own state and only gains what it lacks (a merge).
 */
class Migrate @JvmOverloads constructor(
    private val db: Database,
    private val covers: Path,
    /** The manga this just added to the library, after the commit. */
    private val added: (List<Long>) -> Unit = {},
    /** The trackers whose records name one series on one source's server: Komga and Kavita. */
    private val enhanced: List<Long> = emptyList(),
    private val deleteDownloads: suspend (List<Long>) -> Unit,
) {
    val routes: Map<String, Route> = mapOf("manga.migrate" to { input -> migrate(input) })

    private class Done(val merged: Boolean, val read: Int, val bookmarked: Int, val chapters: Int, val downloads: List<Pair<Long, Boolean>>)

    private suspend fun migrate(input: JsonObject): JsonObject {
        val from = input.long("fromId")
        val to = input.long("toId")
        val replace = input.flag("replace")
        val flags = input["flags"] as? JsonObject ?: throw ApiError(Kind.invalid, "The request needs flags, an object.")
        val chapters = flags.flag("chapters")
        val categories = flags.flag("categories")
        val cover = flags.flag("cover")
        val notes = flags.flag("notes")
        val delete = flags.flag("deleteDownloads")
        if (from == to) throw ApiError(Kind.invalid, "A manga cannot migrate to itself.")

        val staged = if (cover) stageCover(from, to) else null
        var coverWarning: String? = null
        val done = try {
            db.run { c ->
                val done = c.transaction {
                    val addedAt = favorite(c, from)
                    val merge = favorite(c, to) != null
                    val total = c.query("SELECT count(*) FROM chapter WHERE manga_id = ?", to) { it.getInt(1) }.single()
                    if (total == 0) throw ApiError(Kind.invalid, "The target has no chapters. Refresh it first.")
                    val (read, bookmarked) = if (chapters) carryChapters(c, from, to, merge) else 0 to 0
                    if (categories) {
                        if (!merge) c.update("DELETE FROM manga_category WHERE manga_id = ?", to)
                        c.update("INSERT OR IGNORE INTO manga_category (manga_id, category_id) SELECT ?, category_id FROM manga_category WHERE manga_id = ?", to, from)
                    }
                    carryTracks(c, from, to, merge)
                    carryMetas(c, from, to, merge, notes)
                    if (!merge) {
                        c.update(
                            """UPDATE manga SET user_favorite_at = ?, (user_reader_flags, user_chapter_flags) =
                                 (SELECT user_reader_flags, user_chapter_flags FROM manga WHERE id = ?) WHERE id = ?""",
                            addedAt?.takeIf { replace } ?: System.currentTimeMillis(), from, to,
                        )
                    }
                    if (replace) c.update("UPDATE manga SET user_favorite_at = NULL WHERE id = ?", from)
                    val downloads = if (!delete) emptyList() else c.query(
                        "SELECT id, download_path IS NOT NULL FROM chapter WHERE manga_id = ? AND (download_path IS NOT NULL OR id IN (SELECT chapter_id FROM download_queue))", from,
                    ) { it.getLong(1) to (it.getInt(2) == 1) }
                    Done(merge, read, bookmarked, total, downloads)
                }
                // After the commit, so a migration that fails leaves the target's cover alone.
                if (staged != null && !(done.merged && Files.exists(customCover(covers, to)))) try {
                    dropCovers(covers, to, custom = true)
                    Files.move(staged, customCover(covers, to), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
                } catch (e: IOException) {
                    coverWarning = "The custom cover was not copied: ${e.message}"
                }
                done
            }
        } finally {
            staged?.let { withContext(Dispatchers.IO) { Files.deleteIfExists(it) } }
        }
        if (!done.merged) added(listOf(to))

        // The migration stands: a cover that did not go along, or a download that stays on disk, is a warning.
        val warning = if (done.downloads.isEmpty()) null else try {
            deleteDownloads(done.downloads.map { it.first })
            null
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            "The old downloads were not deleted: ${e.message}"
        }
        return buildJsonObject {
            put("merged", done.merged); put("readCount", done.read); put("bookmarkCount", done.bookmarked); put("chapterCount", done.chapters)
            put("deletedDownloadCount", if (warning == null) done.downloads.count { it.second } else 0)
            put("warning", listOfNotNull(coverWarning, warning).joinToString(" ").ifEmpty { null })
        }
    }

    /** When the manga was added to the library, in ms, or null. */
    private fun favorite(c: Connection, id: Long): Long? =
        c.query("SELECT coalesce(user_favorite_at, -1) FROM manga WHERE id = ?", id) { it.getLong(1) }.ifEmpty { throw ApiError(Kind.notFound, "There is no manga $id.") }
            .single().takeIf { it >= 0 }

    /**
     * By chapter number, -1 being one the source did not give: every target chapter up to the highest read one is read,
     * and one with the same number takes the bookmark, the last page and the fetch date, so Updates does not list it as
     * new. `Migrate.plan` counts the same chapters for the window's preview. Returns the chapters newly read and bookmarked.
     */
    private fun carryChapters(c: Connection, from: Long, to: Long, merge: Boolean): Pair<Int, Int> {
        val read = c.update(
            """UPDATE chapter SET user_read = 1 WHERE manga_id = ? AND user_read = 0 AND remote_chapter_number >= 0
               AND $NUMBER <= (SELECT max($NUMBER) FROM chapter WHERE manga_id = ? AND user_read = 1)""", to, from,
        )
        val bookmarked = c.update(
            """UPDATE chapter SET user_bookmark = 1 WHERE manga_id = ? AND user_bookmark = 0 AND remote_chapter_number >= 0
               AND $NUMBER IN (SELECT $NUMBER FROM chapter WHERE manga_id = ? AND user_bookmark = 1)""", to, from,
        )
        // In a merge a date only moves back: a chapter either copy already had is not new.
        c.update(
            """UPDATE chapter SET user_last_page_read = max(user_last_page_read, old.page),
                 state_date_fetch = CASE WHEN ? THEN min(state_date_fetch, old.fetched) ELSE old.fetched END
               FROM (SELECT $NUMBER AS number, max(user_last_page_read) AS page, min(state_date_fetch) AS fetched
                     FROM chapter WHERE manga_id = ? AND remote_chapter_number >= 0 GROUP BY number) AS old
               WHERE manga_id = ? AND $NUMBER = old.number""", if (merge) 1 else 0, from, to,
        )
        return read to bookmarked
    }

    /** An enhanced tracker's record stays behind: it names the old series. [added] binds the target to its own. */
    private fun carryTracks(c: Connection, from: Long, to: Long, merge: Boolean) = c.update(
        """INSERT OR ${if (merge) "IGNORE" else "REPLACE"} INTO manga_track (manga_id, tracker_id, remote_id, remote_url, library_id, title, last_chapter_read,
               total_chapters, status, score, start_date, finish_date, private)
           SELECT ?, tracker_id, remote_id, remote_url, library_id, title, last_chapter_read, total_chapters, status, score,
               start_date, finish_date, private FROM manga_track WHERE manga_id = ? AND NOT ${among("tracker_id")}""",
        to, from, idList(enhanced),
    )

    private fun carryMetas(c: Connection, from: Long, to: Long, merge: Boolean, notes: Boolean) {
        if (!merge) c.update("DELETE FROM metas WHERE scope = 'manga' AND owner = ? AND $VIEW_KEYS", to)
        c.update("INSERT OR IGNORE INTO metas (scope, owner, key, value) SELECT 'manga', ?, key, value FROM metas WHERE scope = 'manga' AND owner = ? AND $VIEW_KEYS", to, from)
        if (notes) c.update(
            """INSERT INTO metas (scope, owner, key, value) SELECT 'manga', ?, key, value FROM metas
               WHERE scope = 'manga' AND owner = ? AND key = ? AND trim(value) != ''
               ON CONFLICT (scope, owner, key) DO UPDATE SET value = excluded.value WHERE ? = 0 OR trim(value) = ''""",
            to, from, NOTES_KEY, if (merge) 1 else 0,
        )
    }

    /** The custom cover's copy beside its place, so only a rename is left after the commit; null with no custom cover. */
    private suspend fun stageCover(from: Long, to: Long): Path? = withContext(Dispatchers.IO) {
        val own = customCover(covers, from)
        if (!Files.isRegularFile(own)) return@withContext null
        val part = Files.createTempFile(own.parent, "$to-", ".part")
        try {
            Files.copy(own, part, StandardCopyOption.REPLACE_EXISTING)
        } catch (e: Exception) {
            Files.deleteIfExists(part)
            throw e
        }
    }

    private fun JsonObject.flag(k: String): Boolean = (this[k] as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull
        ?: throw ApiError(Kind.invalid, "$k is true or false.")
}
