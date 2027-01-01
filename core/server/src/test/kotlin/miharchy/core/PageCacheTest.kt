package miharchy.core

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import java.nio.file.Files
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PageCacheTest {
    private val dir = Files.createTempDirectory("pages")

    /** A PNG by its first bytes and its last chunk, [n] bytes long. */
    private fun png(n: Int) = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47) + ByteArray(n - 12) + byteArrayOf(0x49, 0x45, 0x4E, 0x44, 1, 2, 3, 4)

    @Test
    fun aPageReadAgainOrByTwoCallersIsFetchedOnce() = runBlocking {
        val cache = PageCache(dir)
        val asked = AtomicInteger()
        val gate = CompletableDeferred<Unit>()
        val fetch: suspend () -> ByteArray = { asked.incrementAndGet(); gate.await(); png(100) }
        val both = List(2) { async(Dispatchers.Default) { cache.page("a", fetch) } }
        delay(50)
        gate.complete(Unit)
        both.forEach { assertContentEquals(png(100), it.await()) }
        cache.page("a", fetch)
        assertContentEquals(png(100), PageCache(dir).page("a", fetch), "a restart keeps the page")
        assertEquals(1, asked.get())
    }

    @Test
    fun anIncognitoReadWritesNothingAndItsPagesLeaveWithTheSession() = runBlocking {
        val cache = PageCache(dir)
        cache.page("normal") { png(100) }
        val used = Files.getLastModifiedTime(dir.resolve("normal"))
        delay(20)
        val asked = AtomicInteger()
        val fetch: suspend () -> ByteArray = { asked.incrementAndGet(); png(100) }
        repeat(2) { assertContentEquals(png(100), cache.unkept("private", fetch)) }
        assertContentEquals(png(100), cache.unkept("normal", fetch))
        assertEquals(1, asked.get(), "a page read again, and a page a normal read kept, ask the source for nothing")
        assertEquals(listOf("normal"), Files.list(dir).use { s -> s.map { it.fileName.toString() }.toList() })
        assertEquals(used, Files.getLastModifiedTime(dir.resolve("normal")), "an incognito read leaves no time of use")
        assertEquals(100, cache.privateBytes)
        cache.forget()
        assertEquals(0, cache.privateBytes)
        cache.unkept("private", fetch)
        assertEquals(2, asked.get())
    }

    @Test
    fun theLeastRecentlyUsedPageGoesFirst() = runBlocking {
        val cache = PageCache(dir, cap = 250)
        for (k in listOf("a", "b")) { cache.page(k) { png(100) }; delay(5) }
        cache.get("a")
        cache.page("c") { png(100) }
        assertNull(cache.get("b"))
        assertTrue(cache.has("a") && cache.has("c"))
        assertEquals(200, cache.bytes)
        delay(5)
        cache.get("a")
        val again = PageCache(dir, cap = 100)
        assertTrue(again.has("a") && !again.has("c"), "a restart keeps the order of use")
        assertEquals(100, again.clear())
        assertEquals(0, Files.list(dir).use { it.count() })
    }

    @Test
    fun aFailedOrCutPageIsNotKept() = runBlocking {
        val cache = PageCache(dir)
        assertTrue(runCatching { cache.page("a") { throw ApiError(Kind.source, "down") } }.exceptionOrNull() is ApiError)
        cache.page("a") { png(100).copyOf(60) }
        cache.page("b") { "<html>".toByteArray() }
        assertFalse(cache.has("a") || cache.has("b"))
        assertContentEquals(png(100), cache.page("a") { png(100) })
    }

    @Test
    fun theFillAsksOnceForAPageItCannotKeepAndHoldsItsBudgetOverRestarts() = runBlocking {
        val asked = java.util.Collections.synchronizedList(mutableListOf<Int>())
        val fill = PageFill(this + Dispatchers.Default, budget = 60)
        // Page 6 fails, page 4 is served and not kept.
        val chapter = PageFill.Chapter(1, 20, { it == 4 || it == 6 || it !in asked }) { asked += it; if (it == 6) error("down"); 10 }
        for (index in listOf(5, 5, 5, 8, 9)) { fill.from(chapter, index); delay(100) }
        assertEquals(1, asked.count { it == 6 })
        assertEquals(1, asked.count { it == 4 })
        assertEquals(7, asked.size, "60 bytes at 10 a page, and the page that failed")
    }

    @Test
    fun theFillGoesOutwardAfterTheReaderAndStopsAtItsBudget() = runBlocking {
        val got = java.util.Collections.synchronizedList(mutableListOf(5))
        val fill = PageFill(this + Dispatchers.Default, budget = 40)
        val chapter = PageFill.Chapter(1, 10, { it !in got }) { got += it; 10 }
        val held = CompletableDeferred<Unit>()
        val reader = async(Dispatchers.Default) { fill.first { held.await() } }
        delay(50)
        fill.from(chapter, 5)
        delay(100)
        assertEquals(listOf(5), got.toList(), "the reader's own fetch goes first")
        held.complete(Unit)
        reader.await()
        withTimeout(5000) { while (got.size < 5) delay(5) }
        delay(100)
        assertEquals(listOf(5, 6, 4, 7, 3), got.toList())
        assertEquals(listOf(1, 2, 0, 3), outward(1, 4).toList().let { listOf(1) + it })
    }

    private operator fun kotlinx.coroutines.CoroutineScope.plus(d: kotlinx.coroutines.CoroutineDispatcher) = kotlinx.coroutines.CoroutineScope(coroutineContext + d)
}
