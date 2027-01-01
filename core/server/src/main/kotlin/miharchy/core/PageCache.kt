package miharchy.core

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.nio.file.attribute.FileTime
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger
import kotlin.io.path.name

/** The most incognito pages held in memory: core's heap is 256 MiB. */
const val PRIVATE_PAGE_BYTES = 32L shl 20

/** How long incognito pages stay after the last one was asked for, when no reader said it closed. */
private const val PRIVATE_IDLE_MS = 10 * 60_000L

/** The most the page cache holds on disk. Mihon's chapter_disk_cache holds 100 MiB; a 200-page chapter can be larger. */
const val PAGE_CACHE_BYTES = 512L shl 20

/**
 * Page images read from sources, on disk in [dir], as Mihon's ChapterCache keeps them: a page read again, or a chapter
 * opened again, asks the source for nothing. The page used longest ago goes first once [cap] is passed. A file's time
 * is its last use, so the order survives a restart.
 */
class PageCache(private val dir: Path, private val cap: Long = PAGE_CACHE_BYTES) {
    private val sizes = LinkedHashMap<String, Long>(64, 0.75f, true)   // least recently used first
    private var total = 0L
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val running = ConcurrentHashMap<String, Deferred<ByteArray>>()

    init {
        ownerOnlyDir(dir)
        val files = Files.list(dir).use { s -> s.filter { Files.isRegularFile(it) }.toList() }
        val (parts, kept) = files.partition { it.name.endsWith(".part") }   // a write a crash cut short
        parts.forEach { Files.deleteIfExists(it) }
        kept.sortedBy { Files.getLastModifiedTime(it) }.forEach { f -> Files.size(f).let { sizes[f.name] = it; total += it } }
        trim()
    }

    val bytes: Long get() = synchronized(this) { total }

    fun has(key: String): Boolean = synchronized(this) { sizes.containsKey(key) }

    fun get(key: String): ByteArray? {
        if (synchronized(this) { sizes[key] } == null) return null
        val file = dir.resolve(key)
        return runCatching {
            Files.readAllBytes(file).also { runCatching { Files.setLastModifiedTime(file, FileTime.fromMillis(System.currentTimeMillis())) } }
        }.getOrElse { synchronized(this) { sizes.remove(key)?.let { total -= it } }; null }   // deleted by hand, or evicted since
    }

    private fun put(key: String, bytes: ByteArray) {
        if (bytes.size > cap) return
        val part = Files.createTempFile(dir, key, ".part")
        try {
            Files.write(part, bytes)
            synchronized(this) {
                Files.move(part, dir.resolve(key), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
                total += bytes.size - (sizes.put(key, bytes.size.toLong()) ?: 0)
                trim()
            }
        } finally {
            Files.deleteIfExists(part)
        }
    }

    private fun trim() {
        val oldest = sizes.entries.iterator()
        while (total > cap && oldest.hasNext()) {
            val (key, size) = oldest.next()
            Files.deleteIfExists(dir.resolve(key))
            oldest.remove()
            total -= size
        }
    }

    // Incognito pages: in memory only, least recently used first.
    private val unkeptPages = LinkedHashMap<String, ByteArray>(64, 0.75f, true)   // under this map
    private var unkeptBytes = 0L
    private var expiry: Job? = null

    /**
     * The page for an incognito reader: from memory, else from disk without touching the file's time (a normal read put
     * it there), else from [fetch], and then it stays in memory only.
     */
    suspend fun unkept(key: String, fetch: suspend () -> ByteArray): ByteArray {
        keepFor(PRIVATE_IDLE_MS)
        synchronized(unkeptPages) { unkeptPages[key] }?.let { return it }
        if (has(key)) withContext(Dispatchers.IO) { runCatching { Files.readAllBytes(dir.resolve(key)) }.getOrNull() }?.let { return it }
        val bytes = fetch()
        if (whole(bytes) && bytes.size <= PRIVATE_PAGE_BYTES) synchronized(unkeptPages) {
            unkeptBytes += bytes.size - (unkeptPages.put(key, bytes)?.size ?: 0)
            val oldest = unkeptPages.values.iterator()
            while (unkeptBytes > PRIVATE_PAGE_BYTES) { unkeptBytes -= oldest.next().size; oldest.remove() }
        }
        return bytes
    }

    private fun keepFor(ms: Long) = synchronized(unkeptPages) {
        expiry?.cancel()
        expiry = scope.launch { delay(ms); forget() }
    }

    val privateBytes: Long get() = synchronized(unkeptPages) { unkeptBytes }

    fun forget() = synchronized(unkeptPages) { unkeptPages.clear(); unkeptBytes = 0 }

    /** Deletes every page and answers the bytes freed. */
    fun clear(): Long = synchronized(this) {
        val freed = total
        sizes.keys.forEach { Files.deleteIfExists(dir.resolve(it)) }
        sizes.clear(); total = 0
        freed
    }

    /** The page from disk, else from [fetch], which every caller waiting for this page shares. A caller that goes away stops no fetch. */
    suspend fun page(key: String, fetch: suspend () -> ByteArray): ByteArray {
        withContext(Dispatchers.IO) { get(key) }?.let { return it }
        return running.computeIfAbsent(key) {
            scope.async {
                try {
                    // The fetch before this one may have ended between the caller's read and now.
                    get(key) ?: fetch().also { b -> if (whole(b)) runCatching { put(key, b) }.onFailure { System.err.println("miharchy-core: a page was not cached: $it") } }
                } finally {
                    running.remove(key)
                }
            }
        }.await()
    }
}

/** An image with its end in place: an error page or a file cut short is served once and never kept, so a retry fetches it again. */
internal fun whole(b: ByteArray): Boolean {
    fun tail(n: Int, vararg v: Int) = (maxOf(0, b.size - n)..b.size - v.size).any { i -> v.indices.all { b[i + it] == v[it].toByte() } }
    return when (sniff(b)) {
        "image/jpeg" -> tail(1024, 0xFF, 0xD9)   // some encoders pad the end
        "image/png" -> tail(64, 0x49, 0x45, 0x4E, 0x44)
        "image/webp" -> b.size >= 8 && (0..3).sumOf { (b[4 + it].toLong() and 0xFF) shl (8 * it) } + 8 <= b.size
        "application/octet-stream" -> false
        else -> true
    }
}

/**
 * Fills the page cache with the rest of the chapter being read, outward from the page read last. One page at a time,
 * and none while the reader waits for one, so a source's rate limit goes to the reader first. It stops at [budget]
 * bytes per chapter, once nobody asked for a page in [idleMs], or on the first failure; the next page read starts it again.
 */
class PageFill(private val scope: CoroutineScope, private val budget: Long = PAGE_CACHE_BYTES / 2, private val idleMs: Long = 30_000) {
    /** [missing]: whether page i is not cached. [fetch]: caches page i and answers its size. */
    class Chapter(val id: Long, val pages: Int, val missing: (Int) -> Boolean, val fetch: suspend (Int) -> Int)
    private class Spot(val chapter: Chapter, val index: Int, val stale: Boolean = false) { val at = System.nanoTime() }

    private val reading = AtomicInteger()
    @Volatile private var spot: Spot? = null
    private var running = false   // under this
    // What the fill did in the chapter it is in, over every start: only the running fill touches these.
    private var id = -1L
    private var spent = 0L
    private val refused = HashSet<Int>()

    /** Runs the reader's own fetch: the fill waits for it. */
    suspend fun <T> first(block: suspend () -> T): T {
        reading.incrementAndGet()
        try { return block() } finally { reading.decrementAndGet() }
    }

    fun from(chapter: Chapter, index: Int) {
        spot = Spot(chapter, index)
        synchronized(this) { if (running) return; running = true }
        scope.launch { fill() }
    }

    private suspend fun fill() {
        while (true) {
            val s = spot!!
            if (s.chapter.id != id) { id = s.chapter.id; spent = 0; refused.clear() }
            val next = if (s.stale || spent >= budget || System.nanoTime() - s.at > idleMs * 1_000_000) null
                else outward(s.index, s.chapter.pages).firstOrNull { it !in refused && s.chapter.missing(it) }
            // A page read while this one decided to stop starts the next round here, not a second fill.
            if (next == null) { if (stop(s)) return else continue }
            if (reading.get() > 0) { delay(20); continue }
            val size = runCatching { s.chapter.fetch(next) }.getOrNull()
            // A page that failed, or that is served but never kept (an error page), is the reader's to ask for again.
            if (size == null || s.chapter.missing(next)) refused += next
            if (size == null) { if (stop(s)) return else continue }
            spent += size
        }
    }

    /** Ends the fill after the page it is on. */
    fun stop() { spot?.let { spot = Spot(it.chapter, it.index, stale = true) } }

    private fun stop(s: Spot): Boolean = synchronized(this) { (spot === s).also { if (it) running = false } }
}

/** The pages around [index], nearest first, the later one before the earlier one. */
internal fun outward(index: Int, pages: Int): Sequence<Int> =
    (1 until pages).asSequence().flatMap { d -> sequenceOf(index + d, index - d) }.filter { it in 0 until pages }
