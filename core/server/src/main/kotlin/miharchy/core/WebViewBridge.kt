package miharchy.core

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import yomi.host.WebViewUnavailableException
import yomi.host.WebViews
import java.io.BufferedInputStream
import java.io.BufferedWriter
import java.io.ByteArrayOutputStream
import java.io.OutputStreamWriter
import java.nio.file.Files
import java.nio.file.Path
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

private const val MAX_EVENT_LINE_BYTES = 16 * 1024 * 1024

/**
 * Probes whether [binary] supports `--bridge` mode via `--bridge --check` (handled before Qt GUI init).
 * Pre-bridge helpers (v1.4.0) exit 2 with usage text and return false here.
 */
fun supportsBridge(binary: Path): Boolean {
    if (!Files.isRegularFile(binary) || !Files.isExecutable(binary)) return false
    return runCatching {
        val pb = ProcessBuilder(binary.toString(), "--bridge", "--check")
        pb.environment()["QT_QPA_PLATFORM"] = "offscreen"
        pb.redirectOutput(ProcessBuilder.Redirect.DISCARD)
        pb.redirectError(ProcessBuilder.Redirect.DISCARD)
        val p = pb.start()
        if (!p.waitFor(5, TimeUnit.SECONDS)) {
            p.destroyForcibly()
            return@runCatching false
        }
        p.exitValue() == 0
    }.getOrDefault(false)
}

/**
 * Supervises `miharchy-webview --bridge` lazily for `core/host`'s [WebViews] protocol.
 *
 * - Verifies `--bridge --check` before spawning so older login-only binaries fall back to [WebViewUnavailableException].
 * - Spawns on demand when the first view is created and seeds existing [HostCookieJar] cookies.
 * - Caps concurrent live views at [maxViews] using a non-blocking per-view command queue so the
 *   host's single-threaded main Looper never deadlocks waiting for a slot; reclaims leaked views
 *   whose owning host call has already ended.
 * - Reaps the helper [idleTimeoutMs] after live views return to 0 so idle Chromium RSS drops to 0,
 *   and waits for an exiting helper to finish before respawning on the same profile directory.
 * - On an unexpected helper crash, fails pending eval callbacks, synthesizes `gone`/`presentClosed`,
 *   and respawns on the next call.
 */
class WebViewBridge(
    private val binary: Path,
    private val profileDir: Path,
    private val platform: String? = null,
    private val allowPresent: Boolean = false,
    private val maxViews: Int = 2,
    private val idleTimeoutMs: Long = 180_000L,
    private val seedCookies: () -> Map<String, List<String>> = { emptyMap() },
) {
    private val lock = Any()
    private var proc: Process? = null
    private var stdin: BufferedWriter? = null
    private var intentionallyStopping: Process? = null
    private var exitingProc: Process? = null
    private var checkedSupport: Boolean? = null
    private val activeViews = LinkedHashSet<Int>()
    private val queuedViews = LinkedHashMap<Int, MutableList<String>>()
    private val presentingViews = LinkedHashSet<Int>()
    private val state = MutableStateFlow<JsonElement>(buildJsonObject { put("presenting", false) })
    private val reaper = Executors.newSingleThreadScheduledExecutor { Thread(it, "webview-bridge-reaper").apply { isDaemon = true } }
    private var reapTask: ScheduledFuture<*>? = null
    private val shutdownHook = Thread({ shutdown() }, "webview-bridge-shutdown")

    /** Live topic payload: `{ "presenting": true | false }`, for the window's verification hint. */
    val status: StateFlow<JsonElement> get() = state

    val helperPid: Long? get() = synchronized(lock) { proc?.takeIf { it.isAlive }?.pid() }
    val activeViewCount: Int get() = synchronized(lock) { activeViews.size }
    val queuedViewCount: Int get() = synchronized(lock) { queuedViews.size }

    init {
        Runtime.getRuntime().addShutdownHook(shutdownHook)
    }

    fun send(line: String) {
        val msg = runCatching { Json.parseToJsonElement(line).jsonObject }.getOrNull() ?: return
        val op = msg["wv"]?.jsonPrimitive?.contentOrNull ?: return
        val viewId = msg["view"]?.jsonPrimitive?.intOrNull ?: -1

        var crashedViews: List<Int> = emptyList()
        var reclaimedViews: List<Int> = emptyList()
        var rejectPresentId: Int? = null
        synchronized(lock) {
            when {
                op == "create" -> {
                    cancelReapLocked()
                    if (activeViews.size >= maxViews) {
                        reclaimedViews = reclaimEndedViewsLocked()
                    }
                    if (activeViews.size >= maxViews) {
                        queuedViews.getOrPut(viewId) { mutableListOf() }.add(line)
                    } else {
                        startAndWriteCreateLocked(viewId, line)
                    }
                }
                viewId in queuedViews -> {
                    if (op == "destroy") {
                        queuedViews.remove(viewId)
                        if (activeViews.isEmpty() && queuedViews.isEmpty() && proc != null) armReapLocked()
                    } else {
                        queuedViews[viewId]?.add(line)
                    }
                }
                op == "destroy" -> {
                    val removed = activeViews.remove(viewId)
                    if (presentingViews.remove(viewId)) publishLocked()
                    if (isRunningLocked()) runCatching { writeLineLocked(line) }
                    if (removed) crashedViews = promoteQueuedLocked()
                    if (activeViews.isEmpty() && queuedViews.isEmpty() && proc != null) armReapLocked()
                }
                op == "cookies" -> {
                    if (isRunningLocked()) runCatching { writeLineLocked(line) }
                }
                op == "unpresent" || op == "stop" -> {
                    if (op == "unpresent" && msg["hide"]?.jsonPrimitive?.booleanOrNull == true && presentingViews.remove(viewId)) {
                        publishLocked()
                    }
                    if (isRunningLocked()) runCatching { writeLineLocked(line) }
                }
                op == "present" -> {
                    if (!isRunningLocked() || viewId !in activeViews) {
                        rejectPresentId = viewId
                        return@synchronized
                    }
                    if (allowPresent && presentingViews.add(viewId)) {
                        publishLocked()
                    }
                    try {
                        writeLineLocked(line)
                    } catch (e: Exception) {
                        System.err.println("miharchy-core: webview bridge write failed on present: ${e.message}")
                        crashedViews = handleWriteCrashLocked()
                    }
                }
                else -> {
                    if (!isRunningLocked() || viewId !in activeViews) {
                        if (op == "eval") crashedViews = listOf(viewId)
                        return@synchronized
                    }
                    try {
                        writeLineLocked(line)
                    } catch (e: Exception) {
                        System.err.println("miharchy-core: webview bridge write failed on $op: ${e.message}")
                        crashedViews = handleWriteCrashLocked()
                    }
                }
            }
        }
        reclaimedViews.forEach(WebViews::reclaimLeaked)
        rejectPresentId?.let { id ->
            WebViews.onEvent(buildJsonObject { put("wvEvent", "presentClosed"); put("view", id) })
        }
        if (crashedViews.isNotEmpty()) {
            WebViews.onBridgeCrash(crashedViews)
        }
    }

    /** Reclaims any active views whose owning host call has already finished without calling destroy(). */
    private fun reclaimEndedViewsLocked(): List<Int> {
        val ended = activeViews.filter { WebViews.isCallEnded(it) }
        if (ended.isEmpty()) return emptyList()
        var changedPresent = false
        for (id in ended) {
            activeViews.remove(id)
            if (presentingViews.remove(id)) changedPresent = true
            if (isRunningLocked()) {
                val destroyLine = buildJsonObject { put("wv", "destroy"); put("view", id) }.toString()
                runCatching { writeLineLocked(destroyLine) }
            }
        }
        if (changedPresent) publishLocked()
        return ended
    }

    private fun isRunningLocked(): Boolean = proc?.isAlive == true && stdin != null

    private fun startAndWriteCreateLocked(viewId: Int, line: String) {
        val wasRunning = isRunningLocked()
        ensureStartedLocked()
        try {
            writeLineLocked(line)
            activeViews.add(viewId)
        } catch (e: Exception) {
            System.err.println("miharchy-core: webview bridge write failed on create: ${e.message}")
            resetLocked()
            if (!wasRunning) throw WebViewUnavailableException()
            // An idle helper may have exited just before this create; respawn once.
            ensureStartedLocked()
            try {
                writeLineLocked(line)
                activeViews.add(viewId)
            } catch (retryError: Exception) {
                System.err.println("miharchy-core: webview bridge respawn failed: ${retryError.message}")
                resetLocked()
                throw WebViewUnavailableException()
            }
        }
    }

    private fun writeLineLocked(line: String) {
        val writer = stdin ?: throw IllegalStateException("bridge stdin closed")
        writer.write(line)
        writer.newLine()
        writer.flush()
    }

    private fun ensureStartedLocked() {
        if (isRunningLocked()) return
        if (!Files.isRegularFile(binary) || !Files.isExecutable(binary)) {
            throw WebViewUnavailableException()
        }
        val supported = checkedSupport ?: supportsBridge(binary).also { checkedSupport = it }
        if (!supported) {
            throw WebViewUnavailableException()
        }
        // Wait for any previous helper still shutting down from an idle reap before opening the same profile dir.
        exitingProc?.let { old ->
            terminateProcess(old)
            exitingProc = null
        }
        Files.createDirectories(profileDir)
        val cmd = buildList {
            add(binary.toString())
            add("--bridge")
            add("--profile")
            add(profileDir.toString())
            if (allowPresent) add("--allow-present")
        }
        val pb = ProcessBuilder(cmd)
        if (!platform.isNullOrBlank()) {
            pb.environment()["QT_QPA_PLATFORM"] = platform
            if (platform == "offscreen" && allowPresent) {
                val existing = pb.environment()["QTWEBENGINE_CHROMIUM_FLAGS"].orEmpty()
                if ("--disable-gpu" !in existing) {
                    pb.environment()["QTWEBENGINE_CHROMIUM_FLAGS"] = listOf(existing, "--disable-gpu").filter { it.isNotBlank() }.joinToString(" ")
                }
            }
        }
        val started = pb.start()
        val writer = BufferedWriter(OutputStreamWriter(started.outputStream, Charsets.UTF_8))
        proc = started
        stdin = writer
        intentionallyStopping = null
        System.err.println("miharchy-core: spawned webview bridge pid=${started.pid()} platform=${platform ?: "default"} present=$allowPresent")

        Thread({ readEvents(started) }, "webview-bridge-stdout").apply { isDaemon = true }.start()
        Thread({ forwardStderr(started) }, "webview-bridge-stderr").apply { isDaemon = true }.start()

        // Seed existing HostCookieJar entries before the first view loads.
        val seeded = runCatching { seedCookies() }.getOrDefault(emptyMap())
        for ((url, list) in seeded) {
            if (list.isEmpty()) continue
            val msg = buildJsonObject {
                put("wv", "cookies")
                put("view", 0)
                put("url", url)
                put("cookies", JsonArray(list.map(::JsonPrimitive)))
            }.toString()
            writeLineLocked(msg)
        }
    }

    private fun promoteQueuedLocked(): List<Int> {
        val failed = mutableListOf<Int>()
        while (activeViews.size < maxViews && queuedViews.isNotEmpty()) {
            val it = queuedViews.entries.iterator()
            val (nextId, commands) = it.next()
            it.remove()
            cancelReapLocked()
            try {
                ensureStartedLocked()
                for (cmd in commands) {
                    val obj = runCatching { Json.parseToJsonElement(cmd).jsonObject }.getOrNull()
                    if (obj?.get("wv")?.jsonPrimitive?.contentOrNull == "present" && allowPresent) {
                        presentingViews.add(nextId)
                        publishLocked()
                    }
                    writeLineLocked(cmd)
                }
                activeViews.add(nextId)
            } catch (e: Exception) {
                System.err.println("miharchy-core: promoting queued view $nextId failed: ${e.message}")
                resetLocked()
                failed += nextId
            }
        }
        return failed
    }

    private fun handleWriteCrashLocked(): List<Int> {
        val crashed = activeViews.toList()
        activeViews.clear()
        if (presentingViews.isNotEmpty()) {
            presentingViews.clear()
            publishLocked()
        }
        cancelReapLocked()
        resetLocked()
        return crashed
    }

    /** Reads one UTF-8 line capped at [MAX_EVENT_LINE_BYTES]; oversized lines are drained and skipped. */
    private fun readBoundedLine(stream: BufferedInputStream): String? {
        val buf = ByteArrayOutputStream(256)
        var overflow = false
        while (true) {
            val b = stream.read()
            if (b == -1) {
                if (buf.size() == 0 && !overflow) return null
                break
            }
            if (b == '\n'.code) break
            if (!overflow) {
                if (buf.size() >= MAX_EVENT_LINE_BYTES) {
                    overflow = true
                    buf.reset()
                } else {
                    buf.write(b)
                }
            }
        }
        if (overflow) {
            System.err.println("miharchy-core: dropped oversized webview bridge event (>$MAX_EVENT_LINE_BYTES bytes)")
            return ""
        }
        return buf.toString(Charsets.UTF_8)
    }

    private fun readEvents(p: Process) {
        try {
            val stream = BufferedInputStream(p.inputStream)
            while (true) {
                val line = readBoundedLine(stream) ?: break
                if (line.isBlank()) continue
                val msg = runCatching { Json.parseToJsonElement(line).jsonObject }.getOrNull() ?: continue
                val event = msg["wvEvent"]?.jsonPrimitive?.contentOrNull
                val viewId = msg["view"]?.jsonPrimitive?.intOrNull ?: -1
                var failedPromotion: List<Int> = emptyList()
                if (event == "presentClosed") {
                    synchronized(lock) {
                        if (presentingViews.remove(viewId)) publishLocked()
                    }
                } else if (event == "gone") {
                    synchronized(lock) {
                        val removed = activeViews.remove(viewId)
                        if (presentingViews.remove(viewId)) publishLocked()
                        if (removed) failedPromotion = promoteQueuedLocked()
                        if (activeViews.isEmpty() && queuedViews.isEmpty() && proc === p) armReapLocked()
                    }
                }
                runCatching { WebViews.onEvent(msg) }
                    .onFailure { System.err.println("miharchy-core: webview event failed: ${it.message}") }
                if (failedPromotion.isNotEmpty()) WebViews.onBridgeCrash(failedPromotion)
            }
        } catch (e: Exception) {
            System.err.println("miharchy-core: webview stdout reader ended: ${e.message}")
        } finally {
            val code = runCatching { p.waitFor() }.getOrNull()
            System.err.println("miharchy-core: webview bridge pid=${p.pid()} exited ($code)")
            val crashed: List<Int>
            var failedPromotion: List<Int> = emptyList()
            synchronized(lock) {
                val expected = intentionallyStopping === p
                if (expected) intentionallyStopping = null
                if (exitingProc === p) exitingProc = null
                if (proc === p) {
                    crashed = if (expected) emptyList() else activeViews.toList()
                    activeViews.clear()
                    if (presentingViews.isNotEmpty()) {
                        presentingViews.clear()
                        publishLocked()
                    }
                    cancelReapLocked()
                    resetLocked()
                    if (!expected && queuedViews.isNotEmpty()) {
                        failedPromotion = promoteQueuedLocked()
                    }
                } else {
                    crashed = emptyList()
                }
            }
            if (crashed.isNotEmpty()) WebViews.onBridgeCrash(crashed)
            if (failedPromotion.isNotEmpty()) WebViews.onBridgeCrash(failedPromotion)
        }
    }

    private fun forwardStderr(p: Process) {
        runCatching {
            p.errorStream.bufferedReader(Charsets.UTF_8).forEachLine { line ->
                System.err.println("[wv-bridge] $line")
            }
        }
    }

    private fun armReapLocked() {
        cancelReapLocked()
        if (reaper.isShutdown) return
        reapTask = reaper.schedule({ reapIdle() }, idleTimeoutMs, TimeUnit.MILLISECONDS)
    }

    private fun cancelReapLocked() {
        reapTask?.cancel(false)
        reapTask = null
    }

    private fun reapIdle() {
        val p: Process?
        synchronized(lock) {
            reapTask = null
            if (activeViews.isNotEmpty() || queuedViews.isNotEmpty() || proc == null) return
            p = proc
            intentionallyStopping = p
            exitingProc = p
            resetLocked()
        }
        p?.let {
            terminateProcess(it)
            synchronized(lock) {
                if (exitingProc === it) exitingProc = null
            }
            System.err.println("miharchy-core: reaped idle webview bridge pid=${it.pid()}")
        }
    }

    private fun publishLocked() {
        state.value = buildJsonObject { put("presenting", presentingViews.isNotEmpty()) }
    }

    private fun resetLocked() {
        runCatching { stdin?.close() }
        stdin = null
        proc = null
    }

    private fun terminateProcess(p: Process) {
        if (!p.isAlive) return
        if (p.waitFor(3, TimeUnit.SECONDS)) return
        p.destroy()
        if (p.waitFor(2, TimeUnit.SECONDS)) return
        p.destroyForcibly()
        p.waitFor(2, TimeUnit.SECONDS)
    }

    fun shutdown() {
        runCatching { Runtime.getRuntime().removeShutdownHook(shutdownHook) }
        val p: Process?
        val exiting: Process?
        synchronized(lock) {
            cancelReapLocked()
            p = proc
            exiting = exitingProc
            if (p != null) intentionallyStopping = p
            exitingProc = null
            activeViews.clear()
            queuedViews.clear()
            if (presentingViews.isNotEmpty()) {
                presentingViews.clear()
                publishLocked()
            }
            resetLocked()
        }
        p?.let(::terminateProcess)
        if (exiting != null && exiting !== p) terminateProcess(exiting)
        reaper.shutdownNow()
    }
}

/** Collects every unexpired cookie in [HostCookieJar], grouped by origin URL for bridge seeding. */
internal fun jarSeedCookies(): Map<String, List<String>> = WebViews.seedCookies()
