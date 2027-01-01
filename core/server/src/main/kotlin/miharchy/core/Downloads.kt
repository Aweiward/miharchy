package miharchy.core

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.io.File
import java.nio.ByteBuffer
import java.nio.CharBuffer
import java.nio.charset.CodingErrorAction
import java.nio.file.Files
import java.nio.file.InvalidPathException
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.security.MessageDigest
import java.sql.Connection
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import kotlin.io.path.name

/**
 * The download queue (#367, ADR 0010). Chapters go to `<root>/<source>/<manga>/<chapter>.cbz` with Mihon's names
 * (`DownloadProvider`, `DiskUtil.buildValidFilename` at mihonapp/mihon@1ed58f5e). Every route answers with the
 * status, `{ state: "STARTED" | "STOPPED", queue }`, and the `downloads` topic sends it on each change.
 *
 * A change of the `downloadsPath` setting moves the downloads ([moveTo]); the status then carries `move`.
 *
 * Several sources download at once, one chapter of each at a time ([fill]).
 *
 * ponytail: a crash in the middle of a move leaves the copies made so far in the new folder and
 * the old setting, so the next attempt at that folder is refused as not empty: the user empties it, or picks another.
 */
class Downloads(private val db: Database, private val browse: Browse, private val extensions: Extensions, private val folder: DownloadsFolder) {
    private val root get() = folder.path
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    // Route changes and the picks of the next chapters, one at a time; the downloads read and write the queue on the database's own thread.
    private val ops = Mutex()
    @Volatile private var running = false
    // The chapters downloading now, by id. Only code that holds [ops] adds or removes one.
    private val active = ConcurrentHashMap<Long, Running>()
    // A move holds the downloads back (the queue only fills) and says where it stands in the status.
    @Volatile private var moving = false
    @Volatile private var move: JsonObject? = null
    @Volatile private var moveStarted = 0L

    private class Running(val id: Long, val source: Long) {
        lateinit var job: Job
        @Volatile var progress = 0.0
        /** The path it writes, once known, so another chapter of the same name takes another one. */
        @Volatile var rel: String? = null
    }

    private val state = MutableStateFlow<JsonElement>(JsonNull)
    // One status at a time, so an older one never lands after a newer one. Before init, which publishes.
    private val publishing = Mutex()

    /** The status: the whole of it on subscribe, then each change. */
    val status: StateFlow<JsonElement> get() = state

    init {
        // Only the default folder is created: a folder the user set may be on a disk that is not plugged in, and a new
        // folder there would fill the disk under it.
        if (root == folder.of("")) Files.createDirectories(root)
        // A .part is a download a crash or restart cut short; its chapter is still QUEUED. Only ours: the folder is the user's to choose.
        if (Files.isDirectory(root)) Files.walk(root).use { s -> s.filter { it.name.endsWith(".cbz.part") }.toList() }.forEach(Files::deleteIfExists)
        runBlocking { publish() }
    }

    val routes: Map<String, Route> = mapOf(
        "download.queue" to { _ -> statusJson() },
        "download.enqueue" to { input -> change { enqueue(input.longs("ids")); running = true } },
        "download.dequeue" to { input -> val ids = input.longs("ids"); change(ids) { dequeue(ids) } },
        "download.reorder" to { input ->
            if ("order" in input) change { reorder(input.longs("order")) }
            else {
                val id = input.long("chapterId")
                val to = (input["to"] as? JsonPrimitive)?.intOrNull ?: throw ApiError(Kind.invalid, "to is a queue position from 0.")
                change { reorder(id, to) }
            }
        },
        "download.startNow" to { input -> val id = input.long("chapterId"); change { enqueue(listOf(id)); reorder(id, 0); running = true; makeRoom(id) } },
        "download.start" to { _ -> change { running = true } },
        "download.stop" to { _ -> change(stop = true) { running = false } },
        "download.clear" to { _ -> change(stop = true) { running = false; db.run { c -> c.update("DELETE FROM download_queue") } } },
        "download.delete" to { input ->
            val ids = input.longs("ids")
            // The status too, as every route here: the queue lost these chapters.
            val status = change(ids) { delete(ids) }
            JsonObject(status + ("chapters" to JsonArray(db.run { c -> chapterRows(c, among("ch.id"), idList(ids)) }.map { buildJsonObject { put("id", it["id"]!!); put("isDownloaded", it["isDownloaded"]!!) } })))
        },
    )

    /**
     * One change: every download stops first when [stop] is set, and else those of [cancel], so no file is
     * half written when its rows go. The free places fill again after, when the queue runs, also when [block] fails.
     */
    private suspend fun change(cancel: List<Long> = emptyList(), stop: Boolean = false, block: suspend () -> Unit): JsonObject {
        try {
            ops.withLock {
                try {
                    cancel(active.values.filter { stop || it.id in cancel })
                    block()
                } finally {
                    // A cancelled caller too. fill() waits for no download, so holding [ops] here cannot deadlock.
                    withContext(NonCancellable) { fill() }
                }
            }
        } finally {
            withContext(NonCancellable) { publish() }
        }
        return statusJson()
    }

    /** Under [ops]. A cancelled chapter is still QUEUED, unless its row goes too. */
    private suspend fun cancel(runs: List<Running>) {
        runs.forEach { it.job.cancel() }
        runs.forEach { it.job.join(); active.remove(it.id) }
    }

    /**
     * Mihon's `DownloadManager.startDownloadNow` puts [id] first and starts the queue. A source downloads one chapter at a time, so
     * the one its source is on goes back in line, and so does the last one of the queue when no place is free.
     */
    private suspend fun makeRoom(id: Long) {
        if (active.containsKey(id) || moving) return
        val (source, limit, order) = db.run { c ->
            Triple(
                c.query("SELECT m.source_id FROM chapter ch JOIN manga m ON m.id = ch.manga_id WHERE ch.id = ?", id) { it.getLong(1) }.single(),
                sourceLimit(c), c.query("SELECT chapter_id FROM download_queue ORDER BY position") { it.getLong(1) },
            )
        }
        cancel(active.values.filter { it.source == source })
        cancel(order.mapNotNull { active[it] }.drop(limit - 1))
    }

    private fun sourceLimit(c: Connection) = setting(c, "parallelSourceLimit").content.toInt()

    /**
     * The `downloadsPath` setting names [text], a folder other than the current one (#429). It is refused ([Kind.invalid]) unless it
     * is a new folder or an empty one, outside the current folder and not around it, and no move runs. Otherwise the queue stops
     * and the files are copied in the background. Copy, then delete, so another disk works and a failure can be undone. Once every
     * file is there, the setting is stored, the folder swaps and the originals go. A failure deletes the copies and keeps the old
     * folder and setting. Both end in `move.state`; the queue then runs again if it ran before.
     */
    suspend fun moveTo(text: String) {
        val to = folder.of(text)
        ops.withLock {
            if (moving) throw ApiError(Kind.invalid, "The downloads are moving already. Wait until it ends.")
            val from = folder.path
            if (to.startsWith(from) || from.startsWith(to)) throw ApiError(Kind.invalid, "$to and the current folder $from sit one inside the other.")
            if (Files.exists(to) && !(Files.isDirectory(to) && Files.list(to).use { !it.findAny().isPresent })) {
                throw ApiError(Kind.invalid, "$to is not empty. Pick an empty folder or a new one.")
            }
            moving = true
            val wasRunning = running
            running = false
            cancel(active.values.toList())
            moveStarted = System.currentTimeMillis()
            move = moveStatus("moving", 0, 0, from, to)
            scope.launch { moveFiles(from, to, text, wasRunning) }
        }
        publish()
    }

    private fun moveStatus(state: String, done: Int, total: Int, from: Path, to: Path, error: String? = null) = buildJsonObject {
        put("state", state); put("done", done); put("total", total); put("from", from.toString()); put("to", to.toString()); put("error", error)
        // When it began, so a client can tell this move from the one before it.
        put("startedAt", moveStarted)
    }

    private suspend fun moveFiles(from: Path, to: Path, text: String, wasRunning: Boolean) {
        val copies = mutableListOf<Path>()
        // The folders this move creates, outermost first, for the undo.
        val made = mutableListOf<Path>()
        var done = 0
        var total = 0
        try {
            withContext(Dispatchers.IO) {
                made.addAll(generateSequence(to) { it.parent }.takeWhile { !Files.exists(it) }.toList().reversed())
                Files.createDirectories(to)
                // The chapters core downloaded, by their stored paths: any other file in the folder is the user's, and stays.
                val files = db.run { c -> c.query("SELECT download_path FROM chapter WHERE download_path IS NOT NULL ORDER BY download_path") { it.getString(1) } }
                    .mapNotNull { rel -> runCatching { inside(from, rel) }.getOrNull()?.takeIf { Files.isRegularFile(it) } }
                total = files.size
                var shown = 0L
                for (file in files) {
                    val copy = to.resolve(from.relativize(file).toString())
                    Files.createDirectories(copy.parent)
                    copies.add(copy)
                    Files.copy(file, copy)
                    done++
                    // Not every file: a big folder would make the status the work.
                    if (System.currentTimeMillis() - shown >= 200) {
                        shown = System.currentTimeMillis()
                        move = moveStatus("moving", done, total, from, to)
                        publish()
                    }
                }
                db.run { c -> storeSettings(c, mapOf("downloadsPath" to text)) }
                folder.path = to
            }
            // The move is done now, so nothing here may fail it: an original or a folder that will not go just stays.
            withContext(Dispatchers.IO) {
                copies.forEach { copy -> runCatching { Files.deleteIfExists(from.resolve(to.relativize(copy).toString())) } }
                // Deepest first, so a folder empties before its parent; the default folder stays even empty.
                runCatching {
                    Files.walk(from).use { s -> s.filter { Files.isDirectory(it) && it != folder.default }.toList() }
                        .sortedByDescending { it.nameCount }.forEach { runCatching { Files.deleteIfExists(it) } }
                }
            }
            move = moveStatus("done", done, total, from, to)
        } catch (e: Exception) {
            withContext(NonCancellable + Dispatchers.IO) {
                copies.forEach { runCatching { Files.deleteIfExists(it) } }
                if (Files.isDirectory(to)) Files.walk(to).use { s -> s.filter { Files.isDirectory(it) && it != to }.toList() }
                    .sortedByDescending { it.nameCount }.forEach { runCatching { Files.deleteIfExists(it) } }
                made.reversed().forEach { runCatching { Files.deleteIfExists(it) } }
            }
            move = moveStatus("failed", done, total, from, to, reason(e))
            if (e is CancellationException) throw e
        } finally {
            withContext(NonCancellable) {
                ops.withLock {
                    moving = false
                    if (wasRunning || running) running = true
                    fill()
                }
                publish()
            }
        }
    }

    /** Auto-download (#424): queues [ids] and starts the downloader, as `download.enqueue`. */
    // ponytail: starts at once, as Suwayomi; Mihon starts after the update run, the fix if sites rate-limit core.
    internal suspend fun auto(ids: List<Long>) { change { enqueue(ids); running = true } }

    private suspend fun enqueue(ids: List<Long>) = db.run { c ->
        c.transaction {
            val found = c.query("SELECT id FROM chapter WHERE ${among("id")}", idList(ids)) { it.getLong(1) }.toSet()
            (ids - found).firstOrNull()?.let { throw ApiError(Kind.notFound, "There is no chapter $it.") }
            // A failed chapter goes back in line where it is and keeps its tries.
            c.update("UPDATE download_queue SET state = 'QUEUED', error_kind = NULL, error_message = NULL WHERE ${among("chapter_id")}", idList(ids))
            var next = c.query("SELECT coalesce(max(position), -1) + 1 FROM download_queue") { it.getInt(1) }.single()
            val todo = c.query(
                // Local chapters are files already (#374): dropped with no error.
                """SELECT id FROM chapter WHERE ${among("id")} AND download_path IS NULL AND id NOT IN (SELECT chapter_id FROM download_queue)
                   AND manga_id NOT IN (SELECT id FROM manga WHERE source_id = $LOCAL_SOURCE)""", idList(ids),
            ) { it.getLong(1) }.toSet()
            c.batch("INSERT INTO download_queue (chapter_id, position) VALUES (?, ?)", ids.distinct().filter { it in todo }.map { listOf(it, next++) })
        }
    }

    private suspend fun dequeue(ids: List<Long>) = db.run { c -> c.update("DELETE FROM download_queue WHERE ${among("chapter_id")}", idList(ids)) }

    private suspend fun reorder(id: Long, to: Int) = db.run { c ->
        c.transaction {
            val order = c.query("SELECT chapter_id FROM download_queue ORDER BY position") { it.getLong(1) }.toMutableList()
            if (!order.remove(id)) throw ApiError(Kind.notFound, "Chapter $id is not in the queue.")
            if (to < 0 || to > order.size) throw ApiError(Kind.invalid, "to is from 0 to ${order.size}.")
            order.add(to, id)
            c.batch("UPDATE download_queue SET position = ? WHERE chapter_id = ?", order.mapIndexed { i, ch -> listOf(i, ch) })
        }
    }

    /**
     * The whole queue in [order]. The window's copy can lag the queue, so ids no longer queued are skipped,
     * and queued ids it does not name keep their order after the rest.
     */
    private suspend fun reorder(order: List<Long>) = db.run { c ->
        c.transaction {
            val now = c.query("SELECT chapter_id FROM download_queue ORDER BY position") { it.getLong(1) }
            val named = order.distinct().filter { it in now }
            c.batch("UPDATE download_queue SET position = ? WHERE chapter_id = ?", (named + (now - named.toSet())).mapIndexed { i, ch -> listOf(i, ch) })
        }
    }

    /** Takes [ids] out of the queue and off the disk; a refusal changes neither. */
    private suspend fun delete(ids: List<Long>) {
        // A copy already made in the new folder would stay behind.
        if (moving) throw ApiError(Kind.invalid, "The downloads are moving. Delete them when it ends.")
        val files = db.run { c ->
            c.transaction {
                c.update("DELETE FROM download_queue WHERE ${among("chapter_id")}", idList(ids))
                val rels = c.query("SELECT download_path FROM chapter WHERE ${among("id")} AND download_path IS NOT NULL", idList(ids)) { it.getString(1) }
                c.update("UPDATE chapter SET download_path = NULL WHERE ${among("id")}", idList(ids))
                rels
            }
        }
        withContext(Dispatchers.IO) { files.forEach { Files.deleteIfExists(inside(root, it)) } }
    }

    /**
     * Under [ops]: starts the first QUEUED chapter of each source that has none downloading, in queue order, while fewer than
     * `parallelSourceLimit` download. Mihon's `Downloader.launchDownloaderJob` picks its sources so (Downloader.kt:229-239 at
     * v0.21.3); it also starts a source's next chapter while the last pages of the one before are on their way, which core does not.
     * With nothing left to start and nothing downloading the queue stops.
     */
    private suspend fun fill() {
        active.values.removeIf { it.job.isCompleted }
        if (!running || moving) return
        val (limit, queued) = db.run { c ->
            sourceLimit(c) to c.query(
                """SELECT q.chapter_id, m.source_id FROM download_queue q JOIN chapter ch ON ch.id = q.chapter_id JOIN manga m ON m.id = ch.manga_id
                   WHERE q.state = 'QUEUED' ORDER BY q.position""",
            ) { Running(it.getLong(1), it.getLong(2)) }
        }
        for (next in queued) {
            if (active.size >= limit) break
            if (active.values.none { it.source == next.source }) start(next)
        }
        if (active.isEmpty()) running = false
    }

    private fun start(run: Running) {
        run.job = scope.launch(start = CoroutineStart.LAZY) {
            var saved = true
            try {
                download(run)
            } catch (e: Throwable) {
                // Only a cancel of this download leaves the chapter QUEUED; a source may throw a CancellationException, or an Error, of its own.
                currentCoroutineContext().ensureActive()
                val error = e as? ApiError ?: ApiError(Kind.source, e.message ?: e.javaClass.simpleName)
                try {
                    db.run { c ->
                        c.update("UPDATE download_queue SET state = 'ERROR', tries = tries + 1, error_kind = ?, error_message = ? WHERE chapter_id = ?", error.kind.name, error.message, run.id)
                    }
                } catch (refused: CancellationException) {
                    throw refused
                } catch (refused: Throwable) {
                    System.err.println("miharchy-core: cannot save why chapter ${run.id} failed (${error.message}): ${refused.message}")
                    saved = false
                }
            }
            // Not NonCancellable: [cancel] holds [ops] while it waits for this job. A chapter whose failure is not saved is still QUEUED, so
            // the queue stops rather than try it again at once.
            ops.withLock { active.remove(run.id); if (saved) fill() else running = false }
            publish()
        }
        active[run.id] = run
        run.job.start()
    }

    /** The folder to write in; a folder the user set must be there already. */
    private fun writable(): Path {
        val dir = root
        if (dir != folder.of("") && !Files.isDirectory(dir)) throw ApiError(Kind.notFound, "The download folder $dir is missing. Plug in its disk, or pick another folder in Settings.")
        return dir
    }

    private suspend fun download(run: Running) {
        val id = run.id
        val (source, rel) = target(id)
        val file = inside(writable(), rel)
        val part = file.resolveSibling(file.name + ".part")
        val list = browse.pageList(id, background = true)
        if (list.isEmpty()) throw ApiError(Kind.source, "Chapter does not have any pages to download")
        val limit = db.run { c -> setting(c, "parallelPageLimit").content.toInt() }
        // Pages fetched and not written yet.
        val waiting = ConcurrentLinkedQueue<File>()
        try {
            withContext(Dispatchers.IO) { Files.createDirectories(file.parent) }
            ZipOutputStream(Files.newOutputStream(part)).use { zip ->
                // Images are compressed already.
                zip.setLevel(0)
                coroutineScope {
                    // The next [limit] pages, on their way or waiting for the ones before them: they are written in page order.
                    val ahead = ArrayDeque<Deferred<File>>()
                    for (i in list.indices) {
                        while (ahead.size < limit && i + ahead.size < list.size) {
                            val index = i + ahead.size
                            ahead.add(async { browse.pageFile(id, index).also(waiting::add) })
                        }
                        val page = ahead.removeFirst().await()
                        withContext(Dispatchers.IO) {
                            val type = page.inputStream().use { sniff(it.readNBytes(12)) }
                            // An error page is not a page, as for covers.
                            if (!type.startsWith("image/")) throw ApiError(Kind.source, "Page ${i + 1} of $source is not an image.")
                            zip.putNextEntry(ZipEntry("%03d.%s".format(i + 1, type.removePrefix("image/").replace("jpeg", "jpg"))))
                            Files.copy(page.toPath(), zip)
                            zip.closeEntry()
                            page.delete()
                        }
                        waiting.remove(page)
                        run.progress = (i + 1).toDouble() / list.size
                        publish()
                    }
                }
            }
            // The move and its row go together: a cancel here would leave a file no row points to.
            withContext(NonCancellable + Dispatchers.IO) {
                Files.move(part, file, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
                // Dequeued while the last page wrote: the file goes, and the chapter stays not downloaded.
                val kept = db.run { c ->
                    c.transaction {
                        val queued = c.update("DELETE FROM download_queue WHERE chapter_id = ?", id) == 1
                        if (queued) c.update("UPDATE chapter SET download_path = ? WHERE id = ?", rel, id)
                        queued
                    }
                }
                if (!kept) Files.deleteIfExists(file)
            }
        } finally {
            // Blocking on purpose: a withContext in a cancelled coroutine throws before it runs.
            Files.deleteIfExists(part)
            waiting.forEach { it.delete() }
        }
    }

    /**
     * A chapter a v1.1.1 install downloaded (#372): [write] writes its `.cbz` to the path it gets, and the file lands
     * under Mihon's names as a download does. A chapter core already has downloaded stays as it is, and this is false.
     */
    suspend fun adopt(id: Long, write: (Path) -> Unit): Boolean = ops.withLock {
        // The old folder is being emptied: a file landing there now would be left behind.
        if (moving) throw ApiError(Kind.invalid, "The downloads are moving. Try again when it ends.")
        if (db.run { c -> c.query("SELECT 1 FROM chapter WHERE id = ? AND download_path IS NOT NULL", id) { 1 }.isNotEmpty() }) return@withLock false
        val (_, rel) = target(id)
        val file = inside(writable(), rel)
        val part = file.resolveSibling(file.name + ".part")
        withContext(NonCancellable + Dispatchers.IO) {
            try {
                Files.createDirectories(file.parent)
                write(part)
                Files.move(part, file, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
            } finally {
                Files.deleteIfExists(part)
            }
            db.run { c -> c.update("UPDATE chapter SET download_path = ? WHERE id = ?", rel, id) }
        }
        true
    }

    /** The source's name and the chapter's path under [root], Mihon's names; a second chapter with the same name gets Mihon's hash suffix. */
    private suspend fun target(id: Long): Pair<String, String> {
        val sources = extensions.sources().associate { it["id"]!!.jsonPrimitive.content to it["displayName"]!!.jsonPrimitive.content }
        return db.run { c ->
            val (sourceId, title, name, scanlator, url) = c.query(
                "SELECT m.source_id, m.remote_title, ch.remote_name, ch.remote_scanlator, ch.remote_url FROM chapter ch JOIN manga m ON m.id = ch.manga_id WHERE ch.id = ?", id,
            ) { r -> listOf(r.getLong(1).toString(), r.getString(2), r.getString(3), r.getString(4), r.getString(5)) }.single()
            val source = sources[sourceId] ?: throw ApiError(Kind.notFound, "Source not installed")
            val chapter = chapterDirName(name!!, scanlator)
            val dir = "${validName(source)}/${validName(title!!)}"
            // Taken by a file, or by a chapter downloading now: two sources can share a name.
            val taken = c.query("SELECT 1 FROM chapter WHERE download_path = ? AND id != ?", "$dir/$chapter.cbz", id) { 1 }.isNotEmpty() ||
                active.values.any { it.id != id && it.rel == "$dir/$chapter.cbz" }
            val rel = "$dir/${if (taken) chapter + "_" + md5(url!!).take(6) else chapter}.cbz"
            active[id]?.rel = rel
            source to rel
        }
    }

    private suspend fun publish() = publishing.withLock {
        state.value = statusJson()
    }

    private suspend fun statusJson(): JsonObject {
        val sources = extensions.sources().associate { it["id"]!!.jsonPrimitive.content to it["displayName"]!! }
        val queue = db.run { c ->
            c.query(
                """SELECT q.chapter_id, q.state, q.tries, q.error_kind, q.error_message, ch.remote_name, ch.manga_id, ch.remote_chapter_number,
                          ch.remote_date_upload, m.remote_title, m.source_id
                   FROM download_queue q JOIN chapter ch ON ch.id = q.chapter_id JOIN manga m ON m.id = ch.manga_id ORDER BY q.position""",
            ) { r ->
                val id = r.getLong(1)
                val now = active[id]
                buildJsonObject {
                    put("state", if (now != null) "DOWNLOADING" else r.getString(2))
                    put("progress", now?.progress ?: 0.0)
                    put("tries", r.getInt(3))
                    put("error", r.getString(4)?.let { kind -> buildJsonObject { put("kind", kind); put("message", r.getString(5)) } } ?: JsonNull)
                    put("chapter", buildJsonObject {
                        put("id", id); put("name", r.getString(6)); put("mangaId", r.getLong(7)); put("chapterNumber", r.getDouble(8)); put("uploadDate", r.getLong(9))
                    })
                    val source = r.getLong(11).toString()
                    put("manga", buildJsonObject {
                        put("id", r.getLong(7)); put("title", r.getString(10))
                        put("source", sources[source]?.let { name -> buildJsonObject { put("id", source); put("name", name) } } ?: JsonNull)
                    })
                }
            }
        }
        return buildJsonObject { put("state", if (running) "STARTED" else "STOPPED"); put("queue", JsonArray(queue)); put("move", move ?: JsonNull) }
    }
}

/**
 * The folder downloads live in: the `downloadsPath` setting, or [default] when it is blank (#429). Browse, Downloads, Settings and a
 * move all read [path], and a finished move swaps it. A chapter's `download_path` is relative to it, so the swap changes no row.
 */
class DownloadsFolder(val default: Path, text: String = "") {
    @Volatile var path: Path = runCatching { of(text) }.getOrDefault(default.toAbsolutePath().normalize())

    /** The folder [text] names, [default] when blank. */
    fun of(text: String): Path = try {
        (if (text.isEmpty()) default else Path.of(text)).toAbsolutePath().normalize()
    } catch (e: InvalidPathException) {
        throw ApiError(Kind.invalid, "$text is not a path.")
    }
}

/** A file error as a sentence: Java's own message is often only the path. */
internal fun reason(e: Exception): String = when (e) {
    is java.nio.file.AccessDeniedException -> "Core may not write to ${e.file}."
    is java.nio.file.NoSuchFileException -> "${e.file} is missing."
    is java.nio.file.FileAlreadyExistsException -> "${e.file} exists already."
    is java.nio.file.FileSystemException -> listOfNotNull(e.reason, e.file).joinToString(": ").ifEmpty { e.javaClass.simpleName }
    else -> e.message ?: e.javaClass.simpleName
}

/** [rel] under [root], refused when it would leave it: the downloads and the local manga folder take paths from backups and the sync. */
fun inside(root: Path, rel: String): Path {
    val base = root.toAbsolutePath().normalize()
    val p = try { base.resolve(rel).normalize() } catch (e: java.nio.file.InvalidPathException) { throw ApiError(Kind.invalid, "$rel is not a path.") }
    if (!p.startsWith(base) || p == base) throw ApiError(Kind.invalid, "$rel is outside its folder.")
    return p
}

/** The page entries of a .cbz, in natural order (core's own are zero-padded, so it is their name order): images only, so `ComicInfo.xml` is no page. */
fun cbzPages(file: Path): List<String> = ZipFile(file.toFile()).use { z -> pageEntries(z) }

internal fun pageEntries(z: ZipFile) = pageOrder(z.entries().asSequence().filter { !it.isDirectory }.map { it.name })

/** An archive's entry names that are pages, in natural order. A Mac's zip adds `__MACOSX/._<name>` files, which carry image names but no image. */
fun pageOrder(names: Sequence<String>): List<String> = names
    .filter { isPageName(it) && !it.startsWith("__MACOSX/") && !it.substringAfterLast('/').startsWith(".") }
    .sortedWith(NATURAL).toList()

/** An image by its extension, as Mihon's `ImageUtil.isImage` reads a file name. */
fun isPageName(name: String) = name.substringAfterLast('.', "").lowercase() in setOf("jpg", "jpeg", "png", "gif", "webp", "avif", "heic", "heif", "jxl", "bmp")

fun cbzPage(file: Path, index: Int): ByteArray? = ZipFile(file.toFile()).use { z ->
    val entry = z.getEntry(pageEntries(z).elementAtOrNull(index) ?: return null)
    z.getInputStream(entry).use { input ->
        // One array of the declared size: readBytes() doubles a buffer and then copies it, three times the page. A size
        // a zip does not state, or states too large for a page, is not trusted with the allocation.
        val size = entry.size.takeIf { it in 0..DECLARED_PAGE_BYTES }?.toInt() ?: return@use input.readBytes()
        val page = ByteArray(size)
        val read = input.readNBytes(page, 0, size)
        if (read == size) page else page.copyOf(read)
    }
}

private const val DECLARED_PAGE_BYTES = 64L shl 20

/** Mihon's `ChapterDirNameParts.dirName` with no hash and ASCII allowed: the scanlator and the name made valid together. */
fun chapterDirName(name: String, scanlator: String?): String =
    validName(if (scanlator.isNullOrBlank()) name.ifBlank { "Chapter" } else "${scanlator}_${name.ifBlank { "Chapter" }}", MAX_NAME_BYTES - 11)

const val MAX_NAME_BYTES = 240

/** Mihon's `DiskUtil.buildValidFilename`: FAT's forbidden characters become `_`, and the name fits [maxBytes] of UTF-8. */
fun validName(orig: String, maxBytes: Int = MAX_NAME_BYTES): String {
    val name = orig.trim('.', ' ')
    if (name.isEmpty()) return "(invalid)"
    val sb = StringBuilder(name.length)
    for (ch in name) sb.append(if (ch in '\u0000'..'\u001f' || ch in "\"*/:<>?\\|\u007f") '_' else ch)
    val bytes = sb.toString().toByteArray(Charsets.UTF_8)
    if (bytes.size <= maxBytes) return sb.toString()
    val out = CharBuffer.allocate(maxBytes)
    Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.IGNORE).apply { decode(ByteBuffer.wrap(bytes, 0, maxBytes), out, true); flush(out) }
    return String(out.array(), 0, out.position())
}

private fun md5(s: String) = MessageDigest.getInstance("MD5").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
