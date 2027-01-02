package miharchy.core

import io.ktor.server.cio.CIO
import io.ktor.server.engine.embeddedServer
import eu.kanade.tachiyomi.data.track.anilist.Anilist
import eu.kanade.tachiyomi.data.track.bangumi.Bangumi
import eu.kanade.tachiyomi.data.track.kavita.Kavita
import eu.kanade.tachiyomi.data.track.kitsu.Kitsu
import eu.kanade.tachiyomi.data.track.komga.Komga
import eu.kanade.tachiyomi.data.track.mangabaka.MangaBaka
import eu.kanade.tachiyomi.data.track.mangaupdates.MangaUpdates
import eu.kanade.tachiyomi.data.track.myanimelist.MyAnimeList
import eu.kanade.tachiyomi.data.track.shikimori.Shikimori
import yomi.host.startHost
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.nio.file.Files
import java.nio.file.Path

/**
 * miharchy-core (ADR 0009, ADR 0010). Each path and the port can be overridden, so tests and
 * development never touch the real folders: MIHARCHY_CORE_DATA, MIHARCHY_CORE_CONFIG, MIHARCHY_CORE_PORT.
 */
fun main() {
    System.err.println("miharchy-core: ${coverDecodePath(pinMallocThresholds())}")
    val home = Path.of(System.getProperty("user.home"))
    val data = ownerOnlyDir(System.getenv("MIHARCHY_CORE_DATA")?.let(Path::of) ?: home.resolve(".local/share/miharchy/core"))
    val configFile = System.getenv("MIHARCHY_CORE_CONFIG")?.let(Path::of) ?: home.resolve(".config/miharchy/core.json")
    // The port of a new core.json; after that, the file's url is the one source of the port,
    // because every client reads it from there.
    val asked = System.getenv("MIHARCHY_CORE_PORT")?.toInt()
    val config = loadOrCreateConfig(configFile, asked ?: 4591)
    val port = java.net.URI(config.url).port
    require(asked == null || asked == port) { "MIHARCHY_CORE_PORT is $asked, but $configFile says ${config.url}" }
    val db = Database(data.resolve("core.db"))
    // One host per JVM: every slice gets this one, because each Host has its own source map.
    val host = startHost(data.resolve("host").toFile())
    val webviewBin = System.getenv("MIHARCHY_WEBVIEW_BIN")?.takeIf { it.isNotBlank() }?.let(Path::of)
        ?: home.resolve(".local/share/miharchy/native/miharchy-webview")
    val hasDisplay = !System.getenv("WAYLAND_DISPLAY").isNullOrBlank() || !System.getenv("DISPLAY").isNullOrBlank()
    val envPlatform = System.getenv("MIHARCHY_WEBVIEW_PLATFORM")?.takeIf { it.isNotBlank() }
    val webviewPlatform = envPlatform ?: if (hasDisplay) null else "offscreen"
    val allowPresent = when (System.getenv("MIHARCHY_WEBVIEW_PRESENT")) {
        "1" -> true
        "0" -> false
        else -> webviewPlatform != "offscreen" && hasDisplay
    }
    val idleReapMs = System.getenv("MIHARCHY_WEBVIEW_IDLE_MS")?.toLongOrNull()?.takeIf { it > 0 } ?: 180_000L
    val webviewBridge = if (Files.isRegularFile(webviewBin) && Files.isExecutable(webviewBin) && supportsBridge(webviewBin)) {
        WebViewBridge(
            binary = webviewBin,
            profileDir = data.resolve("webview"),
            platform = webviewPlatform,
            allowPresent = allowPresent,
            idleTimeoutMs = idleReapMs,
            seedCookies = ::jarSeedCookies,
        ).also { bridge ->
            yomi.host.Protocol.bridge = bridge::send
            System.err.println("miharchy-core: webview bridge attached ($webviewBin, platform=${webviewPlatform ?: "default"}, present=$allowPresent)")
        }
    } else {
        val reason = if (Files.isRegularFile(webviewBin)) "does not support --bridge; rebuild via Setup" else "not found"
        System.err.println("miharchy-core: webview binary $reason ($webviewBin); WebView sources unavailable")
        null
    }
    // Read on each challenge, from an OkHttp thread, so a Settings change works at once. A page download can meet a
    // challenge, so the read goes on the page reader.
    eu.kanade.tachiyomi.network.FlareSolverr.settings = { runBlocking { db.readPage(::solver) } }
    val extensions = Extensions(db, host, data.resolve("extensions"))
    runBlocking { extensions.start() }
    // Mihon's ExtensionUpdateJob: a daily read of the repos, so the bar mark can notify about extension updates (#452).
    CoroutineScope(Dispatchers.IO).launch {
        while (true) {
            runCatching { extensions.refresh() }.onFailure { System.err.println("miharchy-core: reading the extension repos failed: ${it.message}") }
            delay(24 * 3_600_000L)
        }
    }
    // The default folder only: a folder the user set is never created.
    val localDefault = Files.createDirectories(data.resolve("local"))
    // A local page fetch reads the folder too, so it reads on the page reader and never queues behind Up next.
    val local = Local { db.readPage { c -> localFolder(c, localDefault) } }
    val folder = DownloadsFolder(data.resolve("downloads"), runBlocking { db.run { c -> setting(c, "downloadsPath").content } })
    val pages = PageCache(data.resolve("pages"))
    val browse = Browse(db, host, extensions, data.resolve("covers"), folder, local, pages)
    val quiet = Quiet()
    CoroutineScope(Dispatchers.IO).launch { browse.shrinkCovers(quiet::await) }
    val trackerStore = TrackerStore(db)
    val http = okhttp3.OkHttpClient()
    val sources = { host.loaded }
    val clients = listOf(
        MyAnimeList(http, trackerStore.of(1)), Anilist(http, trackerStore.of(2)), Kitsu(http, trackerStore.of(3)), Shikimori(http, trackerStore.of(4)),
        Bangumi(http, trackerStore.of(5)), Komga(http, trackerStore.of(6), sources), MangaUpdates(http, trackerStore.of(7)),
        Kavita(http, trackerStore.of(8), sources), MangaBaka(http, trackerStore.of(11)),
    )
    val trackers = Trackers(db, clients, sources)
    // Komga and Kavita bind a manga added to the library (Mihon's bindEnhancedTrackers); the reply never waits for them.
    val added = { ids: List<Long> -> CoroutineScope(Dispatchers.IO).launch { trackers.bindEnhanced(ids) }; Unit }
    val library = Library(db, extensions, data.resolve("covers"), trackers::tenPoint, added)
    val downloads = Downloads(db, browse, extensions, folder)
    browse.autoDownload = downloads::auto
    val migrate = Migrate(db, data.resolve("covers"), added, trackers.enhanced) { ids ->
        downloads.routes.getValue("download.delete")(buildJsonObject { put("ids", JsonArray(ids.map(::JsonPrimitive))) })
    }
    val updates = Updates(db, { id, details -> browse.refresh(id, details, background = true) }, local = local, sourceName = { id ->
        extensions.sources().firstOrNull { it["id"]!!.jsonPrimitive.content == id.toString() }?.get("displayName")?.jsonPrimitive?.content
    }, refreshTracks = { id ->
        // No reply reads these, so core logs them, as Mihon does; a message never holds a token.
        trackers.refresh(listOf(id)).getValue("failed").jsonArray.forEach { System.err.println("miharchy-core: a track of manga $id did not refresh: $it") }
    })
    // No host and no tracker client: a sync never contacts a source or a tracker.
    val sync = Sync(db, data.resolve("sync"), config.url, clients.map { it.id.toInt() }.toSet(), installedSources = {
        extensions.sources().associate { it.getValue("id").jsonPrimitive.content.toLong() to it.getValue("name").jsonPrimitive.content }
    }, trackerLogins = { clients.associate { it.id.toInt() to (it.name to it.isLoggedIn) } })
    val settings = Settings(db, data.resolve("covers"), folder, localDefault, downloads::moveTo, pages)
    Backups(db, sync, data.resolve("backups"))
    val slices = listOf(extensions.routes, browse.routes, library.routes, migrate.routes, downloads.routes, updates.routes, trackers.routes, sync.routes, settings.routes)
    val others = slices.reduce { a, b -> a + b }
    // The move calls the other slices' routes, so its parts pass their checks.
    val move = Move(db, downloads, data, data.resolve("sync")) { route, body -> others.getValue(route)(body) }
    val all = slices + listOf(move.routes)
    // A + B silently keeps one of two routes with the same name.
    check(all.sumOf { it.size } == all.flatMap { it.keys }.toSet().size) { "two slices define the same route" }
    val webviewStatus = webviewBridge?.status ?: MutableStateFlow<JsonElement>(buildJsonObject { put("presenting", false) })
    val core = Core(config.secret, db, routes = others + move.routes, topics = mapOf("downloads" to downloads.status, "updates" to updates.status, "webview" to webviewStatus), images = browse.images, quiet = quiet)
    System.err.println("miharchy-core: listening on 127.0.0.1:$port")
    embeddedServer(CIO, host = "127.0.0.1", port = port) { api(core) }.start(wait = true)
}
