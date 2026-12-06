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
 */
private class ChapterPrefs(private val global: Map<String, String>, private val own: Map<String, String>?, downloadedOnly: Boolean) {
    private fun pick(key: String, choices: Set<String>?, default: String): String =
        (own?.get(PREFIX + key) ?: global[PREFIX + key])?.takeIf { choices == null || it in choices } ?: default
    val unread = pick("chapterFilterUnread", TRI_STATE, "off")
    val downloaded = if (downloadedOnly) "include" else pick("chapterFilterDownloaded", TRI_STATE, "off")
    val bookmarked = pick("chapterFilterBookmarked", TRI_STATE, "off")
    val sort = pick("chapterSort", SORTS, "source")
    val excluded: Set<String> = excluded(pick("excludedScanlators", null, "[]"))
}

/** The names of a JSON list, as `Chapters.excluded` reads it: anything else is no names. */
private fun excluded(json: String): Set<String> = if (json == "[]") emptySet() else try {
    ((Json.parseToJsonElement(json.ifEmpty { "[]" }) as? JsonArray) ?: emptyList()).map { (it as? JsonPrimitive)?.content ?: it.toString() }.toSet()
} catch (e: Exception) {
    emptySet()
}

private fun keeps(state: String, test: Boolean) = state == "off" || test == (state == "include")

/** JavaScript's `Number(text) || 0`. */
private fun number(text: String?): Double = text?.trim()?.toDoubleOrNull()?.takeIf { !it.isNaN() } ?: 0.0

/**
 * A manga's pass over its chapters. The next chapter is the first unread one in reading order; in both sort directions
 * that is the one with the lowest [bestValue] (the chosen sort's), then the lowest [bestOrder] (source order).
 */
private class Scan(val id: Long, val joined: Long) {
    var lastReadMs = 0L
    var anyRead = false
    var unread = 0
    var update = 0L
    var best = 0L
    var bestPage = 0
    var bestValue = 0.0
    var bestOrder = 0
}

/** A manga that made Up next, before its next chapter's name and page count are read. [library] breaks ties in the manga's order. */
private class Ranked(val tier: Int, val at: Long, val library: Int, val title: String, val scan: Scan)

/**
 * Up next for the library, as the window ranked it: each entry is `{ mangaId, chapterId, tier (1 partly read, 2 close
 * to caught up, 3 a fresh update), title, chapter, page, pages, unread, update }`, tier by tier, the latest first in
 * each, equal ones in the Library's order. [installed] holds the source ids of the manga that may show. [nowMs] is the clock.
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
    // The library in its order, with the manga whose source is installed.
    val order = HashMap<Long, Int>()
    val titles = HashMap<Long, String>()
    val joined = HashMap<Long, Long>()
    c.query("SELECT id, remote_title, source_id, user_favorite_at FROM manga WHERE user_favorite_at IS NOT NULL ORDER BY remote_title COLLATE NOCASE, id") { r ->
        if (r.getLong(3).toString() in installed) {
            order[r.getLong(1)] = order.size; titles[r.getLong(1)] = r.getString(2); joined[r.getLong(1)] = r.getLong(4) / 1000
        }
    }
    val freshSince = nowMs / 1000.0 - FRESH_DAYS * 86400
    val ranked = ArrayList<Ranked>()
    fun finish(s: Scan?) {
        if (s == null || s.unread == 0) return
        val prefs = own[s.id]
        val lastRead = s.lastReadMs / 1000
        // A manga hidden on History counts as never read, as on History.
        val hidden = lastRead > 0 && lastRead <= maxOf(cleared, number(prefs?.get(HIDDEN_KEY)))
        val started = !hidden && (lastRead > 0 || s.anyRead)
        val tier = if (started && s.bestPage > 0) 0 else if (started && s.unread <= CLOSE_UNREAD) 1 else if (s.update > freshSince) 2 else return
        ranked += Ranked(tier, if (tier == 2) s.update else lastRead, order.getValue(s.id), titles.getValue(s.id), s)
    }
    // One pass over the library's chapters, a manga at a time. A higher sourceOrder is newer (Rows.kt), so -remote_order stands for it.
    c.prepareStatement(
        """SELECT ch.manga_id, ch.id, ch.remote_order, ch.remote_chapter_number, ch.remote_date_upload, ch.remote_scanlator,
                  ch.user_read, ch.user_bookmark, ch.user_last_page_read, ch.state_date_fetch, ch.download_path IS NOT NULL, h.read_at
           FROM chapter ch LEFT JOIN history h ON h.chapter_id = ch.id
           WHERE ch.manga_id IN (SELECT id FROM manga WHERE user_favorite_at IS NOT NULL) ORDER BY ch.manga_id""",
    ).use { statement ->
        statement.executeQuery().use { r ->
            var scan: Scan? = null
            lateinit var prefs: ChapterPrefs
            var skip = false
            while (r.next()) {
                val manga = r.getLong(1)
                if (scan == null || scan.id != manga) {
                    if (!skip) finish(scan)
                    val joinedAt = joined[manga]
                    skip = joinedAt == null
                    scan = Scan(manga, joinedAt ?: 0)
                    if (!skip) prefs = ChapterPrefs(global, own[manga], downloadedOnly)
                }
                if (skip) continue
                scan.lastReadMs = maxOf(scan.lastReadMs, r.getLong(12))
                val read = r.getInt(7) == 1
                if (prefs.excluded.isNotEmpty() && (r.getString(6) ?: "") in prefs.excluded) continue
                if (!keeps(prefs.unread, !read) || !keeps(prefs.downloaded, r.getInt(11) == 1) || !keeps(prefs.bookmarked, r.getInt(8) == 1)) continue
                if (read) { scan.anyRead = true; continue }
                scan.unread++
                val fetched = r.getLong(10) / 1000
                if (fetched > scan.joined) scan.update = maxOf(scan.update, fetched)
                val rank = -r.getInt(3)
                val value = when (prefs.sort) { "number" -> r.getDouble(4); "uploadDate" -> r.getLong(5).toDouble(); else -> rank.toDouble() }
                if (scan.unread == 1 || value < scan.bestValue || (value == scan.bestValue && rank < scan.bestOrder)) {
                    scan.best = r.getLong(2); scan.bestPage = r.getInt(9); scan.bestValue = value; scan.bestOrder = rank
                }
            }
            if (!skip) finish(scan)
        }
    }
    return entries(c, ranked)
}

/** Tier by tier, the latest first in each: [ranked] is in no order yet. The names and page counts of the winners are read last. */
private fun entries(c: Connection, ranked: List<Ranked>): List<JsonObject> {
    val sorted = ranked.sortedWith(compareBy<Ranked> { it.tier }.thenByDescending { it.at }.thenBy { it.library })
    val chapters = HashMap<Long, Pair<String, Int>>()
    c.query("SELECT id, remote_name, page_count FROM chapter WHERE ${among("id")}", idList(sorted.map { it.scan.best })) { r -> chapters[r.getLong(1)] = r.getString(2) to r.getInt(3) }
    return sorted.map { r ->
        val (name, pages) = chapters.getValue(r.scan.best)
        buildJsonObject {
            put("mangaId", r.scan.id); put("chapterId", r.scan.best); put("tier", r.tier + 1); put("title", r.title); put("chapter", name)
            put("page", r.scan.bestPage); put("pages", maxOf(0, pages)); put("unread", r.scan.unread); put("update", r.scan.update)
        }
    }
}
