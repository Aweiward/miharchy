package miharchy.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.net.ServerSocket
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.nio.file.Files
import java.nio.file.Path
import java.time.Duration
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.fail

/**
 * Kills a real core with SIGKILL at random moments while reading-progress saves run, then restarts it on the same data.
 * Property: the stored lastPageRead is the last save core acknowledged (HTTP 200), or the save in flight when the kill landed.
 * Each save carries a larger page number than the one before, so an older value never passes for the new one.
 */
class ProgressCrashTest {
    @Test
    fun readingProgressSurvivesKillNine() {
        for (seed in listOf(7, 42, 1234)) {
            val dir = Files.createTempDirectory("crash-$seed")
            try {
                runTrial(seed, dir)
            } finally {
                dir.toFile().deleteRecursively()
            }
        }
    }

    private fun runTrial(seed: Int, dir: Path) {
        val random = Random(seed)
        val data = Files.createDirectories(dir.resolve("data"))
        val port = ServerSocket(0).use { it.localPort }
        val secret = "%016x%016x".format(random.nextLong(), random.nextLong())
        val config = dir.resolve("core.json")
        Files.writeString(config, """{"url":"http://127.0.0.1:$port","secret":"$secret"}""")
        val chapter = Database(data.resolve("core.db")).use { db -> runBlocking { seedChapter(db) } }
        val core = CoreProcess(dir.resolve("core.log"), data, config, port, secret)

        var acked = 0
        var pending: Int? = null
        var next = 1
        // Checks the stored value after a restart. The value must be the last acknowledged save or the one in flight.
        fun verify(round: Int) {
            val stored = core.read(chapter)
            if (stored != acked && stored != pending) {
                fail("seed=$seed round=$round: stored lastPageRead $stored; last acknowledged save $acked; in flight $pending")
            }
            acked = stored
            pending = null
        }

        try {
            core.start()
            verify(round = 0)
            repeat(ROUNDS) { round ->
                repeat(random.nextInt(1, 12)) {
                    val page = next++
                    val (status, body) = core.post("chapter.update", save(chapter, page))
                    if (status != 200) fail("seed=$seed: save of page $page got HTTP $status: $body")
                    acked = page
                }
                val page = next++
                if (random.nextInt(3) == 0) {
                    core.kill()
                } else {
                    // A save in flight: the kill lands a random few milliseconds after the request starts.
                    val reply = core.postAsync("chapter.update", save(chapter, page))
                    Thread.sleep(random.nextLong(0, 8))
                    core.kill()
                    val answer = runCatching { reply.get(10, TimeUnit.SECONDS) }.getOrNull()
                    when {
                        answer == null -> pending = page
                        answer.statusCode() == 200 -> acked = page
                        else -> fail("seed=$seed round=$round: save of page $page got HTTP ${answer.statusCode()}: ${answer.body()}")
                    }
                }
                core.start()
                verify(round + 1)
            }
        } finally {
            core.kill()
        }
    }

    private suspend fun seedChapter(db: Database): Long = db.run { c ->
        val manga = c.query("INSERT INTO manga (source_id, remote_url, remote_title) VALUES (7, '/m/crash', 'Crash') RETURNING id") { it.getLong(1) }.single()
        c.query("INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_order, state_date_fetch) VALUES (?, '/m/crash/1', 'Ch. 1', 1, 0, 0) RETURNING id", manga) { it.getLong(1) }.single()
    }

    private fun save(chapter: Long, page: Int) = """{"ids":[$chapter],"lastPageRead":$page}"""

    private companion object {
        const val ROUNDS = 4
    }
}

/** A core in a child JVM on fixed data and port. Each start makes a new HTTP client, so no connection outlives a kill. */
private class CoreProcess(private val log: Path, private val data: Path, private val config: Path, private val port: Int, private val secret: String) {
    private lateinit var process: Process
    private lateinit var client: HttpClient

    fun start() {
        val java = Path.of(System.getProperty("java.home"), "bin", "java").toString()
        val builder = ProcessBuilder(
            java, "-Djava.awt.headless=true", "--enable-native-access=ALL-UNNAMED",
            "-cp", System.getProperty("java.class.path"), "miharchy.core.MainKt",
        ).redirectErrorStream(true).redirectOutput(log.toFile())
        builder.environment().putAll(mapOf("MIHARCHY_CORE_DATA" to data.toString(), "MIHARCHY_CORE_CONFIG" to config.toString(), "MIHARCHY_CORE_PORT" to port.toString()))
        process = builder.start()
        client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build()
        val deadline = System.nanoTime() + Duration.ofSeconds(30).toNanos()
        while (true) {
            if (!process.isAlive) fail("core exited on start: ${log.toFile().readText()}")
            if (runCatching { post("health", "{}") }.getOrNull()?.first == 200) return
            if (System.nanoTime() > deadline) fail("core did not answer health within 30 s: ${log.toFile().readText()}")
            Thread.sleep(100)
        }
    }

    /** SIGKILL on Linux. Safe to call when the process is already gone. */
    fun kill() {
        if (!::process.isInitialized) return
        process.destroyForcibly()
        process.waitFor(10, TimeUnit.SECONDS)
    }

    fun post(route: String, body: String): Pair<Int, String> {
        val reply = client.send(request(route, body), HttpResponse.BodyHandlers.ofString())
        return reply.statusCode() to reply.body()
    }

    fun postAsync(route: String, body: String): CompletableFuture<HttpResponse<String>> =
        client.sendAsync(request(route, body), HttpResponse.BodyHandlers.ofString())

    /** The chapter's lastPageRead, read through core's own route. */
    fun read(chapter: Long): Int {
        val (status, body) = post("chapter.list", """{"ids":[$chapter]}""")
        check(status == 200) { "chapter.list got HTTP $status: $body" }
        return Json.parseToJsonElement(body).jsonObject.getValue("chapters").jsonArray.single().jsonObject
            .getValue("lastPageRead").jsonPrimitive.content.toInt()
    }

    private fun request(route: String, body: String): HttpRequest = HttpRequest.newBuilder(URI.create("http://127.0.0.1:$port/api/$route"))
        .timeout(Duration.ofSeconds(20))
        .header("Authorization", "Bearer $secret")
        .POST(HttpRequest.BodyPublishers.ofString(body))
        .build()
}
