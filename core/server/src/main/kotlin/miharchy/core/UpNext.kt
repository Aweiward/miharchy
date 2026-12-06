package miharchy.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.sql.Connection

// Up next (GLOSSARY.md): the library manga a peek offers, each with its next chapter, in tiers. Derived from read state
// each time; nothing is stored. The `upNext.list` route is in Library.kt.

// ponytail: fixed; Settings rows if they turn out wrong.
private const val CLOSE_UNREAD = 5
private const val FRESH_DAYS = 7
private const val HIDDEN_KEY = "miharchy.historyHiddenAt"
private const val CLEARED_KEY = "miharchy.historyClearedAt"
private const val PREFIX = "miharchy."
private val TRI_STATE = setOf("off", "include", "exclude")
private val SORTS = setOf("source", "number", "uploadDate")

/**
 * A manga's chapter choices, as the window's `Library.chapterPrefs` read them: its own meta over the global one over
 * the default, a value outside the choices counting as unset. [downloaded] is forced to `include` by Downloaded only.
 * Equal choices are one group, so the chapters of a library that keeps the defaults are read in one query.
 */
private data class ChapterPrefs(val unread: String, val downloaded: String, val bookmarked: String, val sort: String, val excluded: Set<String>) {
    /** The chapters a manga of this group shows: its filters, and no excluded scanlator, which the query binds as `?2`. */
    val shown: String = buildList {
        add("1")
        filter(unread, "user_read = 0", "user_read = 1")?.let(::add)
        filter(downloaded, "download_path IS NOT NULL", "download_path IS NULL")?.let(::add)
        filter(bookmarked, "user_bookmark = 1", "user_bookmark = 0")?.let(::add)
        if (excluded.isNotEmpty()) add("coalesce(remote_scanlator, '') NOT IN (SELECT value FROM json_each(?2))")
    }.joinToString(" AND ")

    /** Reading order, the next chapter first; a higher sourceOrder is newer (Rows.kt), so remote_order descending. */
    val reading: String = when (sort) {
        "number" -> "remote_chapter_number, remote_order DESC"
        "uploadDate" -> "coalesce(remote_date_upload, 0), remote_order DESC"
        else -> "remote_order DESC"
    }

    private fun filter(state: String, include: String, exclude: String) = when (state) { "include" -> include; "exclude" -> exclude; else -> null }
}

private fun chapterPrefs(global: Map<String, String>, own: Map<String, String>?, downloadedOnly: Boolean): ChapterPrefs {
    fun pick(key: String, choices: Set<String>?, default: String) = (own?.get(PREFIX + key) ?: global[PREFIX + key])?.takeIf { choices == null || it in choices } ?: default
    return ChapterPrefs(
        pick("chapterFilterUnread", TRI_STATE, "off"), if (downloadedOnly) "include" else pick("chapterFilterDownloaded", TRI_STATE, "off"),
        pick("chapterFilterBookmarked", TRI_STATE, "off"), pick("chapterSort", SORTS, "source"), excluded(pick("excludedScanlators", null, "[]")),
    )
}

/** The names of a JSON list, as `Chapters.excluded` reads it: anything else is no names. */
private fun excluded(json: String): Set<String> = if (json == "[]") emptySet() else try {
    ((Json.parseToJsonElement(json.ifEmpty { "[]" }) as? JsonArray) ?: emptyList()).map { (it as? JsonPrimitive)?.content ?: it.toString() }.toSet()
} catch (e: Exception) {
    emptySet()
}

/** JavaScript's `Number(text) || 0`. */
private fun number(text: String?): Double = text?.trim()?.toDoubleOrNull()?.takeIf { !it.isNaN() } ?: 0.0

/** A manga that made Up next. [library] breaks ties in the manga's order. */
private class Ranked(val tier: Int, val at: Long, val library: Int, val entry: JsonObject)

/**
 * Up next for the library, as the window ranked it: each entry is `{ mangaId, chapterId, tier (1 partly read, 2 close
 * to caught up, 3 a fresh update), title, chapter, page, pages, unread, update }`, tier by tier, the latest first in
 * each, equal ones in the Library's order. [installed] holds the source ids of the manga that may show. [nowMs] is the clock.
 *
 * The chapters are counted by SQLite, a group of manga with the same choices at a time: reading 300,000 chapter rows
 * through JDBC costs more than the whole call may. Only a manga that can still make it has its next chapter read.
 */
fun upNextEntries(c: Connection, installed: Set<String>, downloadedOnly: Boolean, nowMs: Long): List<JsonObject> {
    val keys = listOf("chapterFilterUnread", "chapterFilterDownloaded", "chapterFilterBookmarked", "chapterSort", "excludedScanlators")
        .map { PREFIX + it } + listOf(HIDDEN_KEY, CLEARED_KEY)
    val global = HashMap<String, String>()
    val own = HashMap<Long, HashMap<String, String>>()
    c.query("SELECT scope, owner, key, value FROM metas WHERE scope IN ('global', 'manga') AND ${among("key")}", textList(keys)) { r ->
        if (r.getString(1) == "global") {
            global[r.getString(3)] = r.getString(4)
        } else {
            own.getOrPut(r.getLong(2)) { HashMap() }[r.getString(3)] = r.getString(4)
        }
    }
    val cleared = number(global[CLEARED_KEY])
    // The library in its order, the manga whose source is installed, and the group of each by its chapter choices.
    val library = HashMap<Long, Int>()
    val titles = HashMap<Long, String>()
    val joined = HashMap<Long, Long>()
    val groups = LinkedHashMap<ChapterPrefs, MutableList<Long>>()
    c.query("SELECT id, remote_title, source_id, user_favorite_at FROM manga WHERE user_favorite_at IS NOT NULL ORDER BY remote_title COLLATE NOCASE, id") { r ->
        if (r.getLong(3).toString() in installed) {
            val id = r.getLong(1)
            library[id] = library.size; titles[id] = r.getString(2); joined[id] = r.getLong(4) / 1000
            groups.getOrPut(chapterPrefs(global, own[id], downloadedOnly)) { ArrayList() } += id
        }
    }
    val lastRead = HashMap<Long, Long>()
    c.query("SELECT manga_id, max(read_at) FROM history GROUP BY manga_id") { r -> lastRead[r.getLong(1)] = r.getLong(2) / 1000 }
    val freshSince = nowMs / 1000.0 - FRESH_DAYS * 86400
    val ranked = ArrayList<Ranked>()
    for ((prefs, ids) in groups) {
        val args = listOfNotNull(idList(ids), if (prefs.excluded.isEmpty()) null else textList(prefs.excluded))
        // The manga that can still make Up next, with what its tier needs besides its next chapter.
        class Count(val unread: Int, val update: Long, val started: Boolean)
        val counts = LinkedHashMap<Long, Count>()
        c.query(
            """SELECT manga_id, sum(user_read = 1), sum(user_read = 0), coalesce(max(CASE WHEN user_read = 0 THEN state_date_fetch END), 0), sum(user_read = 0 AND user_last_page_read > 0)
               FROM chapter WHERE manga_id IN (SELECT value FROM json_each(?1)) AND ${prefs.shown} GROUP BY manga_id""",
            *args.toTypedArray(),
        ) { r ->
            val id = r.getLong(1)
            val unread = r.getInt(3)
            // The newest unread chapter fetched after the manga joined the library; none is no update.
            val update = (r.getLong(4) / 1000).takeIf { it > joined.getValue(id) } ?: 0L
            val read = lastRead[id] ?: 0
            // A manga hidden on History counts as never read, as on History.
            val hidden = read > 0 && read <= maxOf(cleared, number(own[id]?.get(HIDDEN_KEY)))
            val started = !hidden && (read > 0 || r.getInt(2) > 0)
            if (unread > 0 && (started && (unread <= CLOSE_UNREAD || r.getInt(5) > 0) || update > freshSince)) counts[id] = Count(unread, update, started)
        }
        if (counts.isEmpty()) continue
        c.query(
            """SELECT ch.manga_id, ch.id, ch.user_last_page_read, ch.remote_name, ch.page_count FROM chapter ch WHERE ch.id IN
                 (SELECT (SELECT id FROM chapter WHERE manga_id = m.value AND user_read = 0 AND ${prefs.shown} ORDER BY ${prefs.reading} LIMIT 1) FROM json_each(?1) m)""",
            *listOfNotNull(idList(counts.keys), args.getOrNull(1)).toTypedArray(),
        ) { r ->
            val id = r.getLong(1)
            val n = counts.getValue(id)
            val page = r.getInt(3)
            val tier = if (n.started && page > 0) 0 else if (n.started && n.unread <= CLOSE_UNREAD) 1 else if (n.update > freshSince) 2 else return@query
            ranked += Ranked(tier, if (tier == 2) n.update else lastRead[id] ?: 0, library.getValue(id), buildJsonObject {
                put("mangaId", id); put("chapterId", r.getLong(2)); put("tier", tier + 1); put("title", titles.getValue(id)); put("chapter", r.getString(4))
                put("page", page); put("pages", maxOf(0, r.getInt(5))); put("unread", n.unread); put("update", n.update)
            })
        }
    }
    return ranked.sortedWith(compareBy<Ranked> { it.tier }.thenByDescending { it.at }.thenBy { it.library }).map { it.entry }
}
