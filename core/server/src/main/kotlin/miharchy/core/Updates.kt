package miharchy.core

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.JsonUnquotedLiteral
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import java.sql.Connection

/**
 * Library update runs (#368, ADR 0010): [refresh] fetches each manga's chapters, one source at a time per source and up
 * to [SOURCES] sources at once, as Suwayomi's `Updater`. Every route answers with the status,
 * `{ isRunning, stopped, finishedJobs, totalJobs, skippedMangasCount, lastUpdateTimestamp (ms), failed: [{ mangaId, title, source, kind, message }] }`,
 * and the `updates` topic sends it on each change. Unlike Suwayomi, a stop keeps the counts until the next run. The last
 * run's `failed` is kept in a global meta (#435), so it survives a restart until the next run starts.
 *
 * The choices are core's settings (#375, `Settings.kt`): the three skip filters and `globalUpdateInterval` in hours, 0 for off. [hour] and [tick] are
 * there for tests.
 */
class Updates(
    private val db: Database, private val refresh: suspend (Long, Boolean) -> Unit, private val hour: Long = 3_600_000, tick: Long = 60_000,
    /** Local manga whose folder is gone are skipped, not failed (#374). */
    private val local: Local? = null,
    /** A source's display name, or null when it is not installed; the failure then names the source id. */
    private val sourceName: suspend (Long) -> String? = { null },
    /** `track.refresh` for one manga (#438), run after its fetch when `refreshTracksOnUpdate` is on. */
    private val refreshTracks: suspend (Long) -> Unit = {},
) : AutoCloseable {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    // Starts and stops one at a time; the counts change under [lock], from several sources at once.
    private val ops = Mutex()
    private val lock = Any()
    @Volatile private var job: Job? = null
    private var running = false
    // The last run ended by update.stop, so a client can tell a stop from an end.
    private var stopped = false
    private var total = 0
    private var finished = 0
    private var skipped = 0
    private val failed = mutableListOf<JsonObject>()
    // Writes of [failed] one at a time, so the last write holds the newest list.
    private val saving = Mutex()
    @Volatile private var last = 0L
    // With no run yet, the schedule counts from core's start, as Suwayomi's first scheduling waits one interval.
    private val born = System.currentTimeMillis()
    private val state = MutableStateFlow<JsonElement>(JsonNull)

    /** The status: the whole of it on subscribe, then each change. */
    val status: StateFlow<JsonElement> get() = state

    init {
        last = runBlocking { setting(LAST)?.toLongOrNull() ?: 0 }
        // Unreadable JSON counts as no failures.
        runBlocking { setting(FAILED) }?.let { runCatching { Json.parseToJsonElement(it).jsonArray.map { e -> e.jsonObject } }.getOrNull() }?.let { failed += it }
        publish()
        scope.launch {
            while (true) {
                delay(tick)
                try { scheduled() } catch (e: CancellationException) { throw e } catch (e: Exception) { e.printStackTrace() }
            }
        }
    }

    val routes: Map<String, Route> = mapOf(
        "update.status" to { _ -> statusJson() },
        "update.list" to { input -> list(input.long("since")) },
        // categories: ids to update, every manga in them; none or [] is the whole library, by each category's includeInUpdate.
        "update.start" to { input -> start((input["categories"] as? JsonArray)?.let { input.longs("categories") }?.takeIf { it.isNotEmpty() }) },
        "update.stop" to { _ ->
            ops.withLock {
                // Before the cancel: the run's last status already says stopped.
                if (job?.isActive == true) synchronized(lock) { stopped = true }
                job?.cancelAndJoin()
                synchronized(lock) { running = false }
            }
            publish()
            statusJson()
        },
    )

    override fun close() = scope.cancel()

    /**
     * What the Updates view reads: the chapters of library manga uploaded after [since] (ms), as `chapter.list` gives them
     * for the whole library, and `mangas`, the manga of those chapters, as `library.list` gives them. Both hold only the
     * fields the view reads.
     */
    @OptIn(ExperimentalSerializationApi::class)
    private suspend fun list(since: Long): JsonObject {
        // The chapters come manga by manga, so ranges of manga ids, read at once on a connection each, join in order.
        val (low, high) = db.read { c ->
            c.query("SELECT coalesce(min(id), 0), coalesce(max(id), 0) FROM manga WHERE user_favorite_at IS NOT NULL") { it.getLong(1) to it.getLong(2) }.single()
        }
        fun edge(i: Int) = low + (high - low + 1) * i / PARTS
        val parts = db.readParts(PARTS) { c, i -> chapterPart(c, since, if (i == 0) Long.MIN_VALUE else edge(i), if (i == PARTS - 1) Long.MAX_VALUE else edge(i + 1) - 1) }
        val chapters = StringBuilder("[")
        val ids = LinkedHashSet<Long>()
        for (p in parts) {
            if (chapters.length > 1 && p.json.isNotEmpty()) chapters.append(',')
            chapters.append(p.json)
            ids += p.ids
        }
        chapters.append(']')
        return db.read { c ->
            val cats = mangaCategories(c, ids)
            val metas = mangaMetas(c, ids)
            val mangas = c.query("SELECT id, remote_title, remote_cover IS NOT NULL, user_favorite_at FROM manga WHERE ${among("id")}", idList(ids)) { r ->
                val id = r.getLong(1)
                buildJsonObject {
                    put("id", id); put("title", r.getString(2)); put("thumbnailUrl", if (r.getInt(3) == 1) "/api/cover/$id" else null)
                    put("inLibraryAt", seconds(r.getLong(4))); put("categories", cats[id]!!); put("meta", metas[id]!!)
                }
            }
            buildJsonObject { put("mangas", JsonArray(mangas)); put("chapters", JsonUnquotedLiteral(chapters.toString())) }
        }
    }

    /** The chapters of the manga with ids in [from]..[to], as a JSON array's elements, and those manga's ids. */
    private class Part(val json: StringBuilder, val ids: Set<Long>)

    private fun chapterPart(c: Connection, since: Long, from: Long, to: Long): Part {
        // Written by SQLite (printf, json_quote) and appended as it comes off the cursor: a tree of thousands of objects costs
        // more to build and to encode than the text does, and the reply is the same bytes.
        val json = StringBuilder()
        val ids = LinkedHashSet<Long>()
        // INDEXED BY: with no table statistics the planner prefers walking every chapter of each manga with an update, to skip the sort.
        // +manga_id keeps the range off the manga_id index, which would read every chapter row of the range.
        c.prepareStatement(
            """SELECT ch.manga_id,
                      printf('{"id":%d,"mangaId":%d,"name":%s,"uploadDate":%d,"isRead":%s,"isBookmarked":%s,"lastPageRead":%d,"isDownloaded":%s,"scanlator":%s,"fetchedAt":%d,"sourceOrder":%d}',
                             ch.id, ch.manga_id, json_quote(ch.remote_name), ch.remote_date_upload, iif(ch.user_read = 1, 'true', 'false'),
                             iif(ch.user_bookmark = 1, 'true', 'false'), ch.user_last_page_read, iif(ch.download_path IS NOT NULL, 'true', 'false'),
                             json_quote(ch.remote_scanlator), ch.state_date_fetch / 1000, n.total - ch.remote_order)
               FROM chapter ch INDEXED BY chapter_remote_date_upload_index JOIN manga m ON m.id = ch.manga_id
               JOIN (SELECT manga_id, count(*) AS total FROM chapter
                     WHERE manga_id IN (SELECT manga_id FROM chapter WHERE remote_date_upload > ? AND +manga_id BETWEEN ? AND ?) GROUP BY manga_id) n ON n.manga_id = ch.manga_id
               WHERE m.user_favorite_at IS NOT NULL AND ch.remote_date_upload > ? AND ch.manga_id BETWEEN ? AND ? ORDER BY ch.manga_id, ch.remote_order, ch.id""",
        ).use { p ->
            p.setLong(1, since); p.setLong(2, from); p.setLong(3, to); p.setLong(4, since); p.setLong(5, from); p.setLong(6, to)
            p.executeQuery().use { r ->
                while (r.next()) {
                    if (json.isNotEmpty()) json.append(',')
                    ids += r.getLong(1)
                    json.append(r.getString(2))
                }
            }
        }
        return Part(json, ids)
    }

    private suspend fun scheduled() {
        val hours = db.run { c -> setting(c, "globalUpdateInterval").content.toDouble() }
        if (hours > 0 && System.currentTimeMillis() - (if (last > 0) last else born) >= hours * hour) start(null)
    }

    /** `started` says whether this call began the run; one runs at a time. */
    private suspend fun start(categories: List<Long>?): JsonObject {
        val began = ops.withLock {
            // Unknown categories fail even while a run goes.
            val (todo, skip) = select(categories)
            if (job?.isActive == true) return@withLock false
            val now = System.currentTimeMillis()
            db.run { c ->
                c.update("INSERT INTO metas (scope, owner, key, value) VALUES ('global', 0, ?, ?) ON CONFLICT (scope, owner, key) DO UPDATE SET value = excluded.value", LAST, now.toString())
                c.update("DELETE FROM metas WHERE scope = 'global' AND owner = 0 AND key = ?", FAILED)
            }
            synchronized(lock) { last = now; running = true; stopped = false; total = todo.size; finished = 0; skipped = skip; failed.clear() }
            publish()
            job = scope.launch { work(todo) }
            true
        }
        return JsonObject(statusJson() + ("started" to JsonPrimitive(began)))
    }

    private suspend fun work(todo: List<Pair<Long, Long>>) {
        try {
            val permits = Semaphore(SOURCES)
            coroutineScope {
                for ((source, ids) in todo.groupBy({ it.second }, { it.first })) launch { permits.withPermit { ids.forEach { one(it, source) } } }
            }
        } finally {
            withContext(NonCancellable) { synchronized(lock) { running = false }; publish() }
        }
    }

    /**
     * Mihon's `LibraryUpdateJob` rule: details come with the chapters when `updateMangas` is on, and for a manga that has
     * never had them (not initialized) or has no cover.
     */
    private suspend fun details(id: Long) = db.run { c ->
        setting(c, "updateMangas").content == "true" ||
            c.query("SELECT 1 FROM manga WHERE id = ? AND state_initialized = 1 AND coalesce(remote_cover, '') != ''", id) { 1 }.isEmpty()
    }

    /** A failed manga counts as finished, with its reason, and the run goes on. */
    private suspend fun one(id: Long, source: Long) {
        val error = try {
            refresh(id, details(id))
            if (flag("refreshTracksOnUpdate")) tracks(id)
            null
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            // A refresh that wraps a stop in its own error is still a stop, never a failure.
            currentCoroutineContext().ensureActive()
            (e as? ApiError)?.let { it.kind to it.message.orEmpty() } ?: (Kind.`internal` to "${e::class.java.simpleName}: ${e.message}")
        }
        val entry = error?.let { (kind, message) ->
            // A lookup that fails never stops the run: the entry keeps its reason without the name.
            val title = try { db.run { c -> c.query("SELECT remote_title FROM manga WHERE id = ?", id) { it.getString(1) }.firstOrNull() } } catch (e: CancellationException) { throw e } catch (e: Exception) { null }.orEmpty()
            val name = try { sourceName(source) } catch (e: CancellationException) { throw e } catch (e: Exception) { null }
            buildJsonObject { put("mangaId", id); put("title", title); put("source", name ?: source.toString()); put("kind", kind.name); put("message", message) }
        }
        synchronized(lock) {
            finished++
            if (entry != null) failed += entry
        }
        publish()
        if (entry != null) saveFailed()
    }

    /** Mihon logs a failed track refresh and the update goes on: the manga's chapters came, so it never counts as failed. */
    private suspend fun tracks(id: Long) {
        try {
            refreshTracks(id)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            System.err.println("miharchy-core: refreshing the tracks of manga $id failed: ${e.message}")
        }
    }

    private suspend fun saveFailed() = saving.withLock {
        val json = synchronized(lock) { JsonArray(failed.toList()).toString() }
        db.run { c ->
            c.update("INSERT INTO metas (scope, owner, key, value) VALUES ('global', 0, ?, ?) ON CONFLICT (scope, owner, key) DO UPDATE SET value = excluded.value", FAILED, json)
        }
    }

    /**
     * The library manga to update, with their sources, and how many were skipped. With [categories], every manga in them;
     * without, Mihon's `LibraryUpdateJob` rule: the INCLUDE categories, or the UNSET ones when none is, and never a manga
     * in an EXCLUDE one. Both then drop what Suwayomi's skip filters drop (`Updater.addCategoriesToUpdateQueue`).
     */
    private suspend fun select(categories: List<Long>?): Pair<List<Pair<Long, Long>>, Int> {
        val skipUnread = flag("excludeUnreadChapters")
        val skipNotStarted = flag("excludeNotStarted")
        val skipCompleted = flag("excludeCompleted")
        // Mihon's MANGA_OUTSIDE_RELEASE_PERIOD (#440): a manga with no next update yet is never skipped.
        val due = if (flag("excludeOutsideReleasePeriod")) FetchInterval.window(java.time.ZonedDateTime.now()).second else Long.MAX_VALUE
        val (todo, candidates) = db.run { c ->
            val cats = c.query("SELECT id, include_in_update FROM category") { it.getLong(1) to it.getString(2) }.toMap()
            categories?.firstOrNull { it !in cats }?.let { throw ApiError(Kind.notFound, "There is no category $it.") }
            val (included, excludedAll) = includeRule(cats)
            val chosen = categories?.toSet() ?: included
            val excluded = if (categories == null) excludedAll else emptySet()
            val inCats = c.query("SELECT manga_id, category_id FROM manga_category") { it.getLong(1) to it.getLong(2) }
                .groupBy({ it.first }, { it.second })
            val candidates = c.query(
                """SELECT m.id, m.source_id, m.remote_update_strategy, m.remote_status, m.state_initialized,
                          count(ch.id), coalesce(sum(ch.user_read = 0), 0),
                          coalesce((SELECT max(h.read_at) FROM history h WHERE h.manga_id = m.id), 0), m.remote_url,
                          coalesce(m.state_chapter_next_update, 0)
                   FROM manga m LEFT JOIN chapter ch ON ch.manga_id = m.id
                   WHERE m.user_favorite_at IS NOT NULL GROUP BY m.id ORDER BY m.remote_title COLLATE NOCASE""",
            ) { r -> Candidate(r.getLong(1), r.getLong(2), r.getInt(3), r.getInt(4), r.getInt(5) == 1, r.getInt(6), r.getInt(7), r.getLong(8), r.getString(9), r.getLong(10)) }
                .filter { m -> categoriesOf(inCats, m.id).any { it in chosen } }
            val todo = candidates.filter { m ->
                m.strategy == 0 &&
                    (!skipUnread || m.unread == 0) &&
                    // Marking chapters read sets no read time, so a read chapter counts as started too.
                    (!skipNotStarted || !m.initialized || m.lastReadAt > 0 || m.chapters > m.unread) &&
                    (!skipCompleted || m.status != COMPLETED) &&
                    m.nextUpdate <= due &&
                    categoriesOf(inCats, m.id).none { it in excluded }
            }
            todo to candidates.size
        }
        // Outside the database's thread, as Local reads a setting through it.
        val kept = todo.filter { it.source.toString() != LOCAL_SOURCE || local == null || local.exists(it.url) }
        return kept.map { it.id to it.source } to candidates - kept.size
    }

    private class Candidate(
        val id: Long, val source: Long, val strategy: Int, val status: Int, val initialized: Boolean,
        val chapters: Int, val unread: Int, val lastReadAt: Long, val url: String, val nextUpdate: Long,
    )

    private suspend fun flag(key: String) = db.run { c -> setting(c, key).content == "true" }

    private suspend fun setting(key: String): String? = db.run { c ->
        c.query("SELECT value FROM metas WHERE scope = 'global' AND owner = 0 AND key = ?", key) { it.getString(1) }.firstOrNull()
    }

    private fun publish() {
        synchronized(lock) { state.value = statusJson() }
    }

    private fun statusJson(): JsonObject = synchronized(lock) {
        buildJsonObject {
            put("isRunning", running); put("stopped", stopped); put("finishedJobs", finished); put("totalJobs", total); put("skippedMangasCount", skipped)
            put("lastUpdateTimestamp", last)
            put("failed", JsonArray(failed.toList()))
        }
    }

    private companion object {
        const val SOURCES = 5
        // update.list reads its chapters in this many ranges of manga ids at once; at most Database.READERS.
        const val PARTS = 4
        const val COMPLETED = 2
        // The start of the last run, kept so the schedule survives a restart; Suwayomi's lastUpdateTimestamp.
        const val LAST = "miharchy.lastUpdateTimestamp"
        // The last run's failures, as the status's `failed`.
        const val FAILED = "miharchy.lastUpdateFailed"
    }
}
