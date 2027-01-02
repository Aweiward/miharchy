package miharchy.core

import eu.kanade.tachiyomi.network.CloudflareChallengeException
import eu.kanade.tachiyomi.network.HttpException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import tachiyomi.domain.chapter.service.ChapterRecognition
import yomi.host.Host
import yomi.host.WebViewCallState
import yomi.host.WebViewInteractionRequiredException
import yomi.host.WebViewUnavailableException
import yomi.host.WebViews
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.security.MessageDigest
import java.sql.Connection
import java.sql.ResultSet
import java.util.Base64
import java.util.concurrent.Executors

/** An image route's reply. */
class Image(val bytes: ByteArray, val contentType: String)

/** An image route: the path segments after `/api/<kind>/` in, the image out. */
typealias ImageRoute = suspend (List<String>) -> Image

/**
 * One call into the host, with its errors mapped to ADR 0010's kinds. A source that blocks
 * (a WebView latch, a stuck socket) times out; ponytail: its thread is abandoned, not stopped.
 */
suspend fun Host.call(req: JsonObject, seconds: Long = 120): JsonElement {
    val background = req["background"]?.jsonPrimitive?.booleanOrNull == true
    val callState = WebViewCallState(interactive = !background)
    val job = CoroutineScope(Dispatchers.IO).async { handle(req, callState) }
    try {
        return withTimeout(seconds * 1000) {
            select<JsonElement> {
                job.onAwait { it }
                callState.rejected.onAwait { err ->
                    job.cancel()
                    throw err
                }
            }
        }
    } catch (e: TimeoutCancellationException) {
        job.cancel()
        throw ApiError(Kind.network, "The source did not answer within $seconds s.")
    } catch (e: CancellationException) {
        // The caller stopped (a download or update stop): not a source failure.
        job.cancel()
        throw e
    } catch (e: ApiError) {
        throw e
    } catch (e: Exception) {
        val chain = generateSequence<Throwable>(e) { it.cause }.toList()
        chain.firstNotNullOfOrNull { it as? WebViewInteractionRequiredException }?.let { throw ApiError(Kind.verification, it.message.orEmpty()) }
        chain.firstNotNullOfOrNull { it as? WebViewUnavailableException }?.let { throw ApiError(Kind.webview, it.message.orEmpty()) }
        chain.firstNotNullOfOrNull { it as? CloudflareChallengeException }?.let {
            throw ApiError(Kind.cloudflare, "${it.url} shows a Cloudflare challenge.")
        }
        if (e is IllegalArgumentException && e.message.orEmpty().startsWith("unknown source")) {
            throw ApiError(Kind.notFound, "The source ${req["source"]?.jsonPrimitive?.content} is not installed.")
        }
        if (e is IllegalArgumentException && e.message.orEmpty().startsWith("no setting")) throw ApiError(Kind.invalid, e.message.orEmpty())
        chain.firstNotNullOfOrNull { it as? HttpException }?.let { throw ApiError(Kind.network, "The site answered HTTP ${it.code}.") }
        if (e is IOException) throw ApiError(Kind.network, "${e::class.java.simpleName}: ${e.message}")
        throw ApiError(Kind.source, "${e::class.java.simpleName}: ${e.message}")
    } finally {
        callState.ended = true
        WebViews.destroyOwned(callState)
    }
}


/**
 * Browsing and reading on the source side (#365): source listings, manga details and chapter lists
 * in Mihon's tables, chapter pages, and covers and page images fetched through the source's client.
 */
/** [downloads]: the downloads folder, whose .cbz files the reader reads with no network (#367). */
class Browse(
    private val db: Database, private val host: Host, private val extensions: Extensions, private val covers: Path, private val downloads: DownloadsFolder,
    private val local: Local = Local { downloads.default.resolveSibling("local") },
    private val pageCache: PageCache = PageCache(covers.resolveSibling("pages")),
) {
    /** Gets the chapters each refresh queues for auto-download (#424). Main sets it to the download queue. */
    var autoDownload: suspend (List<Long>) -> Unit = {}

    private val pages = object : LinkedHashMap<Long, List<JsonObject>>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Long, List<JsonObject>>) = size > 50
    }

    // For writes the page route starts but does not wait for.
    private val background = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val fill = PageFill(background)

    // The cached pages on their way to a download, see [pageFile].
    private val pageFiles = ownerOnlyDir(covers.resolveSibling("page-files"))

    init {
        ownerOnlyDir(covers)
        // Left by a run that crashed before the downloader deleted them.
        Files.list(pageFiles).use { s -> s.toList() }.forEach(Files::deleteIfExists)
    }

    val routes: Map<String, Route> = mapOf(
        "source.list" to { _ -> buildJsonObject { put("sources", JsonArray(extensions.sources())) } },
        "source.popular" to { input -> listing(input, "popular") },
        "source.latest" to { input -> listing(input, "latest") },
        "source.search" to { input -> listing(input, "search") },
        "source.filters" to { input -> buildJsonObject { put("filters", call(op("filters", input.source()))) } },
        "source.settings" to { input -> buildJsonObject { put("settings", call(op("settings", input.source()))) } },
        "source.setSetting" to { input ->
            val accepted = call(buildJsonObject { put("op", "setSetting"); put("source", input.source()); put("key", input.text("key")); put("value", input["value"] ?: JsonNull) })
            buildJsonObject { put("accepted", accepted); put("settings", call(op("settings", input.source()))) }
        },
        "source.setCookies" to { input -> setCookies(input) },
        "manga.get" to { input -> buildJsonObject { put("manga", detail(input.id("id"))) } },
        "manga.refresh" to { input -> refresh(input.id("id"), manual = true, background = input.background()) },
        "manga.related" to { input -> related(input.id("id")) },
        "manga.setCover" to { input -> setCover(input.id("id"), input.text("path")) },
        "manga.resetCover" to { input -> resetCover(input.id("id")) },
        "covers.refresh" to { _ -> refreshCovers() },
        // By manga (mangaIds) or by chapter (ids), as Downloads.autoDeleteQuery asks. unread and since (upload time in ms)
        // narrow it, so the bar mark's poll reads only the recent unread chapters (#386).
        "chapter.list" to { input ->
            val (key, col) = if ("ids" in input) "ids" to "ch.id" else "mangaIds" to "ch.manga_id"
            val ids = (input[key] as? JsonArray)?.map { it.jsonPrimitive.longOrNull ?: throw ApiError(Kind.invalid, "$key holds numbers.") }
                ?: throw ApiError(Kind.invalid, "The request needs mangaIds or ids, a list of ids.")
            val unread = input["unread"]?.let { (it as? JsonPrimitive)?.booleanOrNull ?: throw ApiError(Kind.invalid, "unread is true or false.") } ?: false
            val since = input["since"]?.let { (it as? JsonPrimitive)?.longOrNull ?: throw ApiError(Kind.invalid, "since is a time in ms.") }
            val where = among(col) + (if (unread) " AND ch.user_read = 0" else "") + (if (since != null) " AND ch.remote_date_upload > ?" else "")
            val args = listOfNotNull<Any>(idList(ids), since).toTypedArray()
            buildJsonObject { put("chapters", JsonArray(db.run { c -> chapterRows(c, where, *args) })) }
        },
        "chapter.pages" to { input ->
            chapterPages(
                input.id("id"),
                (input["private"] as? JsonPrimitive)?.booleanOrNull == true,
                input.background(),
            )
        },
        // The reader closed an incognito session: its pages leave core's memory.
        "page.forget" to { _ -> pageCache.forget(); JsonObject(emptyMap()) },
    )

    val images: Map<String, ImageRoute> = mapOf(
        // cover/<manga> is the original; cover/<manga>/<width> is at most that wide, for a grid.
        "cover" to { path ->
            val id = path.getOrNull(0)?.toLongOrNull()
            val width = path.getOrNull(1)?.let { it.toIntOrNull() ?: -1 }
            if (id == null || path.size > 2 || (width != null && width <= 0)) throw ApiError(Kind.notFound, "No such cover.")
            if (width == null) cover(id) else coverThumb(id, width)
        },
        // page/<chapter>/<index>, with optional /private (incognito) and/or /background (preload) flags.
        "page" to { path ->
            val chapter = path.getOrNull(0)?.toLongOrNull()
            val index = path.getOrNull(1)?.toIntOrNull()
            val flags = path.drop(2)
            val private = "private" in flags
            val background = "background" in flags
            if (chapter == null || index == null || flags.any { it != "private" && it != "background" } || flags.size != flags.toSet().size) {
                throw ApiError(Kind.notFound, "No such page.")
            }
            page(chapter, index, private, background)
        },
    )

    /** Source 0 is the local folder (#374); the host has no such source. Its images never go through `download`, which deletes the file it returns. */
    private suspend fun call(req: JsonObject, seconds: Long = 120): JsonElement =
        if (req["source"]?.jsonPrimitive?.content == LOCAL_SOURCE) local.handle(req) else host.call(req, seconds)

    /**
     * What the WebView login (#98, `miharchy-webview`) brought back: [webCookies] for the site, and the user agent that
     * earned them as the override for the site and its subdomains.
     */
    private suspend fun setCookies(input: JsonObject): JsonObject {
        input.source()
        val site = input.text("url").toHttpUrlOrNull() ?: throw ApiError(Kind.invalid, "url is an http or https address.")
        val userAgent = input.text("userAgent").takeIf { it.isNotBlank() } ?: throw ApiError(Kind.invalid, "userAgent is empty.")
        val cookies = (input["cookies"] as? JsonArray)?.map { it as? JsonObject ?: throw ApiError(Kind.invalid, "cookies holds objects.") }
            ?: throw ApiError(Kind.invalid, "The request needs cookies, a list.")
        val stored = webCookies(site, cookies)
        // The host's setCookies parses each one against a URL on its own domain, so a login that went through
        // auth.site.com keeps auth.site.com's host-only cookies there. They replace the site's stored cookies, so a
        // cookie the user signed out of goes, even when the WebView holds none for the site.
        host.call(buildJsonObject {
            put("op", "setCookies"); put("site", site.topPrivateDomain() ?: site.host)
            put("cookies", JsonArray(stored.map { (url, raw) -> buildJsonObject { put("url", url); put("cookie", raw) } }))
        })
        host.call(buildJsonObject { put("op", "setUserAgent"); put("url", HttpUrl.Builder().scheme(site.scheme).host(site.topPrivateDomain() ?: site.host).build().toString()); put("userAgent", userAgent) })
        return buildJsonObject { put("stored", stored.size) }
    }

    private suspend fun listing(input: JsonObject, op: String): JsonObject {
        val source = input.source()
        val page = (input["page"] as? JsonPrimitive)?.intOrNull ?: 1
        val reply = call(buildJsonObject {
            put("op", op); put("source", source); put("page", page)
            if (op == "search") {
                put("query", (input["query"] as? JsonPrimitive)?.contentOrNull ?: "")
                (input["filters"] as? JsonArray)?.let { put("filters", it) }
            }
            if (input.background()) put("background", true)
        }).jsonObject
        val found = reply["mangas"]!!.jsonArray.map { it.jsonObject }.filter { it.s("url") != null }
        val mangas = db.run { c -> c.transaction { found.map { upsertListed(c, source.toLong(), it) } } }
        return buildJsonObject { put("hasNextPage", reply["hasNextPage"]!!); put("mangas", JsonArray(mangas)) }
    }

    /** A manga a listing shows. Details the user already loaded stay as they are, as in Mihon. */
    private fun upsertListed(c: Connection, source: Long, m: JsonObject): JsonObject = c.prepareStatement(
        """INSERT INTO manga (source_id, remote_url, remote_title, remote_cover) VALUES (?, ?, ?, ?)
           ON CONFLICT (source_id, remote_url) DO UPDATE SET
             remote_title = CASE WHEN excluded.remote_title != '' AND (state_initialized = 0 OR remote_title = '') THEN excluded.remote_title ELSE remote_title END,
             remote_cover = CASE WHEN state_initialized = 0 THEN coalesce(excluded.remote_cover, remote_cover) ELSE remote_cover END
           RETURNING id, remote_title, remote_cover, user_favorite_at""",
    ).use { p ->
        p.setLong(1, source); p.setString(2, m.s("url")); p.setString(3, m.s("title") ?: ""); p.setString(4, m.s("thumbnailUrl"))
        p.executeQuery().use { r ->
            r.next()
            buildJsonObject {
                put("id", r.getLong(1)); put("title", r.getString(2))
                put("thumbnailUrl", if (r.getString(3) != null) "/api/cover/${r.getLong(1)}" else null)
                put("inLibrary", r.getObject(4) != null)
            }
        }
    }

    private class Row(val id: Long, val source: Long, val fields: JsonObject)

    private fun row(c: Connection, id: Long): Row = c.prepareStatement(
        """SELECT id, source_id, remote_url, remote_title, remote_author, remote_artist, remote_description, remote_genre,
                  remote_status, remote_cover, remote_update_strategy, remote_memo, user_favorite_at, state_initialized
           FROM manga WHERE id = ?""",
    ).use { p ->
        p.setLong(1, id)
        p.executeQuery().use { r ->
            if (!r.next()) throw ApiError(Kind.notFound, "There is no manga $id.")
            Row(r.getLong(1), r.getLong(2), buildJsonObject {
                put("url", r.getString(3)); put("title", r.getString(4)); put("author", r.getString(5)); put("artist", r.getString(6))
                put("description", r.getString(7)); put("genre", r.getString(8)); put("status", r.getInt(9)); put("thumbnailUrl", r.getString(10))
                put("updateStrategy", if (r.getInt(11) == 1) "ONLY_FETCH_ONCE" else "ALWAYS_UPDATE")
                put("memo", Json.parseToJsonElement(r.getString(12))); put("favoriteAt", r.getObject(13)?.let { r.getLong(13) })
                put("initialized", r.getInt(14) == 1)
            })
        }
    }

    /** The host's own manga fields, as `update` takes them. */
    private fun hostManga(row: Row) = JsonObject(row.fields.filterKeys { it != "favoriteAt" })

    /** With `fetchInterval` as stored (#440: negative is the user's, 0 not calculated yet) and `nextUpdate` in ms, null when unknown. */
    private suspend fun detail(id: Long, background: Boolean = false): JsonObject {
        val (row, chapters, extra) = db.run { c -> Triple(row(c, id), chapters(c, id), mangaCategories(c, listOf(id))[id]!! to mangaMetas(c, listOf(id))[id]!!) }
        val (interval, next) = db.run { c ->
            c.query("SELECT state_chapter_fetch_interval, state_chapter_next_update FROM manga WHERE id = ?", id) { it.getInt(1) to it.getObject(2)?.let { _ -> it.getLong(2) } }.single()
        }
        return JsonObject(mangaJson(row, chapters, extra.first, extra.second, background) + mapOf("fetchInterval" to JsonPrimitive(interval), "nextUpdate" to JsonPrimitive(next)))
    }

    /** The fields `Browse.toManga` reads today. */
    private suspend fun mangaJson(row: Row, chapters: List<JsonObject>, categories: JsonArray, meta: JsonArray, background: Boolean = false): JsonObject {
        val f = row.fields
        val source = extensions.sources().firstOrNull { it["id"]!!.jsonPrimitive.content == row.source.toString() }
        val urls = source?.let {
            runCatching {
                call(buildJsonObject {
                    put("op", "urls"); put("source", row.source.toString()); put("manga", hostManga(row))
                    put("chapters", JsonArray(chapters.map { ch -> buildJsonObject { put("url", ch["url"]!!); put("name", ch["name"]!!) } }))
                    if (background) put("background", true)
                }, seconds = 10).jsonObject
            }.getOrNull()
        }
        val chapterUrls = urls?.get("chapters")?.jsonArray
        return buildJsonObject {
            put("id", row.id)
            put("sourceId", row.source.toString())
            put("source", source?.let { s -> buildJsonObject { put("displayName", s["displayName"]!!) } } ?: JsonNull)
            put("url", f["url"]!!)
            put("realUrl", urls?.get("manga") ?: JsonNull)
            put("title", f["title"]!!)
            put("author", f["author"]!!); put("artist", f["artist"]!!); put("description", f["description"]!!)
            put("genre", genres(f.s("genre")))
            put("status", status(f["status"]!!.jsonPrimitive.intOrNull ?: 0))
            put("thumbnailUrl", coverRoute(coverTag(covers, row.id, f.s("thumbnailUrl")), row.id))
            put("hasCustomCover", withContext(Dispatchers.IO) { Files.isRegularFile(customCover(covers, row.id)) })
            put("inLibrary", f["favoriteAt"] !is JsonNull)
            put("initialized", f["initialized"]!!)
            put("inLibraryAt", seconds(f["favoriteAt"]?.jsonPrimitive?.longOrNull))
            put("categories", categories)
            put("meta", meta)
            put("chapters", JsonArray(chapters.mapIndexed { i, ch ->
                val realUrl = chapterUrls?.getOrNull(i)
                if (realUrl == null) ch else JsonObject(ch + ("realUrl" to realUrl))
            }))
        }
    }

    /**
     * The source's own suggestions for manga [id]: `{supported: false}` when the source gives none (the local source, a source
     * not installed, one without related titles), else `{supported: true, mangas}`, each stored and shaped as a listing's.
     */
    private suspend fun related(id: Long): JsonObject {
        val row = db.run { c -> row(c, id) }
        val source = row.source.toString()
        val unsupported = buildJsonObject { put("supported", false) }
        if (source == LOCAL_SOURCE || extensions.sources().none { it["id"]!!.jsonPrimitive.content == source }) return unsupported
        val reply = host.call(buildJsonObject { put("op", "related"); put("source", source); put("manga", hostManga(row)) }, seconds = 30).jsonObject
        if ((reply["supported"] as? JsonPrimitive)?.booleanOrNull != true) return unsupported
        // Sites list the manga itself, or one title twice: both go before anything is stored.
        val found = (reply["mangas"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
            .filter { !it.s("url").isNullOrBlank() && it.s("url") != row.fields.s("url") }.distinctBy { it.s("url") }
        val mangas = if (found.isEmpty()) emptyList() else db.run { c -> c.transaction { found.map { upsertListed(c, row.source, it) } } }
        return buildJsonObject { put("supported", true); put("mangas", JsonArray(mangas)) }
    }

    private fun chapters(c: Connection, mangaId: Long) = chapterRows(c, "ch.manga_id = ?", mangaId)

    /**
     * Fetches details and chapters, as `fetchMangaAndChapters` does. Read state survives: chapters match by URL. With [details]
     * false (a library update, Mihon's `updateMangas` rule) the details the source sends back are dropped, whatever they hold.
     * The local source reads the disk anyway, so it always takes them. [manual] (`manga.refresh`) always recalculates the
     * fetch interval (#440), as Mihon's manual fetch does.
     */
    internal suspend fun refresh(id: Long, details: Boolean = true, manual: Boolean = false, background: Boolean = false): JsonObject {
        val (row, known) = db.run { c -> row(c, id) to hostChapters(c, id) }
        val fetched = details || row.source.toString() == LOCAL_SOURCE
        val reply = call(buildJsonObject {
            put("op", "update"); put("source", row.source.toString()); put("manga", hostManga(row))
            put("chapters", JsonArray(known))
            put("needsDetails", fetched); put("needsChapters", true)
            if (background) put("background", true)
        }).jsonObject
        // An extension may echo the manga it was given, or send back a blank one: either way the stored details stay.
        val m = if (fetched) reply["manga"]!!.jsonObject else hostManga(row)
        val list = reply["chapters"]!!.jsonArray.map { it.jsonObject }.filter { it.s("url") != null }
        // An empty list is a source failure, never a reason to drop the chapters the user has read.
        if (list.isEmpty()) throw ApiError(Kind.source, "The source returned no chapters for ${row.fields.s("title")}.")
        // A details page the source no longer parses gives a blank title. Mihon never stores one.
        val title = m.s("title")?.takeIf { it.isNotBlank() } ?: row.fields.s("title").orEmpty()
        // Many sources leave the number unset; Mihon reads it from the names, with the whole list for context.
        val numbers = ChapterRecognition.parseChapterNumbers(
            title,
            list.map { ChapterRecognition.Chapter(it.s("name").orEmpty(), it["chapterNumber"]?.jsonPrimitive?.contentOrNull?.toDoubleOrNull() ?: -1.0) },
        ).map { n -> n.chapter?.let(ChapterRecognition::toDouble) ?: -1.0 }
        val coverChanged = fetched && m.s("thumbnailUrl") != null && m.s("thumbnailUrl") != row.fields.s("thumbnailUrl")
        db.run { c ->
            c.transaction {
                c.prepareStatement(
                    """UPDATE manga SET remote_title = ?, remote_author = ?, remote_artist = ?, remote_description = ?, remote_genre = ?,
                         remote_status = ?, remote_cover = coalesce(?, remote_cover), remote_update_strategy = ?, remote_memo = ?,
                         state_initialized = max(state_initialized, ?), state_chapter_last_update = ? WHERE id = ?""",
                ).use { p ->
                    p.setString(1, title); p.setString(2, m.s("author")); p.setString(3, m.s("artist"))
                    p.setString(4, m.s("description")); p.setString(5, m.s("genre")); p.setInt(6, m["status"]?.jsonPrimitive?.intOrNull ?: 0)
                    p.setString(7, m.s("thumbnailUrl")); p.setInt(8, if (m.s("updateStrategy") == "ONLY_FETCH_ONCE") 1 else 0)
                    p.setString(9, (m["memo"] as? JsonObject ?: JsonObject(emptyMap())).toString())
                    p.setInt(10, if (fetched) 1 else 0); p.setLong(11, System.currentTimeMillis()); p.setLong(12, id)
                    p.executeUpdate()
                }
                val now = System.currentTimeMillis()
                c.prepareStatement(
                    """INSERT INTO chapter (manga_id, remote_url, remote_name, remote_scanlator, remote_chapter_number, remote_date_upload,
                         remote_order, remote_memo, state_date_fetch) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                       ON CONFLICT (manga_id, remote_url) DO UPDATE SET remote_name = excluded.remote_name,
                         remote_scanlator = excluded.remote_scanlator, remote_chapter_number = excluded.remote_chapter_number,
                         remote_date_upload = CASE WHEN excluded.remote_date_upload = 0 THEN remote_date_upload ELSE excluded.remote_date_upload END,
                         remote_order = excluded.remote_order, remote_memo = excluded.remote_memo""",
                ).use { p ->
                    list.forEachIndexed { i, ch ->
                        p.setLong(1, id); p.setString(2, ch.s("url")); p.setString(3, ch.s("name") ?: ""); p.setString(4, ch.s("scanlator"))
                        p.setDouble(5, numbers[i])
                        p.setLong(6, ch["dateUpload"]?.jsonPrimitive?.longOrNull ?: 0); p.setInt(7, i)
                        p.setString(8, (ch["memo"] as? JsonObject ?: JsonObject(emptyMap())).toString()); p.setLong(9, now)
                        p.addBatch()
                    }
                    p.executeBatch()
                }
                // Chapters the source no longer lists go, as in Mihon.
                val urls = list.map { it.s("url")!! }.toSet()
                val gone = known.mapNotNull { it.s("url") }.filter { it !in urls }
                c.prepareStatement("DELETE FROM chapter WHERE manga_id = ? AND remote_url = ?").use { p -> gone.forEach { p.setLong(1, id); p.setString(2, it); p.addBatch() }; p.executeBatch() }
                val knownUrls = known.mapNotNull { it.s("url") }.toSet()
                val added = c.query("SELECT id, remote_url FROM chapter WHERE manga_id = ?", id) { it.getLong(1) to it.getString(2) }
                    .filter { it.second !in knownUrls }.map { it.first }
                // Mihon's syncChaptersWithSource: an unchanged list keeps a next update still to come, unless the user asked.
                val (storedNext, storedInterval) = c.query("SELECT coalesce(state_chapter_next_update, 0), state_chapter_fetch_interval FROM manga WHERE id = ?", id) { it.getLong(1) to it.getInt(2) }.single()
                if (manual || added.isNotEmpty() || gone.isNotEmpty() || storedInterval == 0 || storedNext < FetchInterval.window(java.time.ZonedDateTime.now()).first) {
                    FetchInterval.store(c, id, storedInterval)
                }
                autoDownloads(c, id, added, known.firstOrNull()?.get("chapterNumber")?.jsonPrimitive?.doubleOrNull)
            }
        }.let { queue ->
            // A failed auto-download never fails the refresh that found the chapters.
            if (queue.isNotEmpty()) try { autoDownload(queue) } catch (e: CancellationException) { throw e } catch (e: Exception) {
                System.err.println("miharchy-core: auto-download of $queue failed: $e")
            }
        }
        if (coverChanged) dropCovers(covers, id)
        val fresh = detail(id, background = background)
        return buildJsonObject {
            put("manga", JsonObject(fresh - "chapters"))
            put("chapters", fresh["chapters"]!!)
        }
    }

    /** The stored chapters with every field the host's `update` takes, so a source that hands them back keeps them. */
    private fun hostChapters(c: Connection, mangaId: Long): List<JsonObject> = c.prepareStatement(
        "SELECT remote_url, remote_name, remote_chapter_number, remote_scanlator, remote_date_upload, remote_memo FROM chapter WHERE manga_id = ? ORDER BY remote_order",
    ).use { p ->
        p.setLong(1, mangaId)
        p.executeQuery().use { r ->
            generateSequence {
                if (!r.next()) null else buildJsonObject {
                    put("url", r.getString(1)); put("name", r.getString(2)); put("chapterNumber", r.getDouble(3))
                    put("scanlator", r.getString(4)); put("dateUpload", r.getLong(5)); put("memo", Json.parseToJsonElement(r.getString(6)))
                }
            }.toList()
        }
    }

    private suspend fun chapterPages(id: Long, private: Boolean, background: Boolean = false): JsonObject {
        // A fill an earlier normal read started would go on writing pages while this chapter is read in incognito.
        if (private) fill.stop()
        val count = archive(id)?.let { file -> withContext(Dispatchers.IO) { cbzPages(file).size } } ?: pageList(id, fresh = false, private = private, background = background).size
        return buildJsonObject {
            put("pages", JsonArray((0 until count).map { JsonPrimitive("/api/page/$id/$it") }))
            put("chapter", readState(id))
        }
    }

    /** The chapter's .cbz when it is downloaded and on disk, else null. */
    private suspend fun archive(id: Long): Path? {
        val rel = db.readPage { c -> c.query("SELECT download_path FROM chapter WHERE id = ?", id) { it.getString(1) }.firstOrNull() } ?: return null
        val file = inside(downloads.path, rel)
        return file.takeIf { withContext(Dispatchers.IO) { Files.isRegularFile(it) } }
    }

    // On the writer thread, behind any save in flight: a chapter reopened during a slow save resumes where that save left it.
    private suspend fun readState(id: Long): JsonObject = db.run { c ->
        c.query("SELECT user_read, user_last_page_read FROM chapter WHERE id = ?", id) { r ->
            buildJsonObject { put("id", id); put("isRead", r.getInt(1) == 1); put("lastPageRead", r.getInt(2)) }
        }.firstOrNull() ?: throw ApiError(Kind.notFound, "There is no chapter $id.")
    }

    private data class Listed(val source: String, val chapter: JsonObject, val pageCount: Int)

    /**
     * A chapter's page list: the source's list when [fresh], else the one cached since it was last fetched.
     * A new page count is stored before the call returns, unless [awaitCount] is false: the page route never waits for a write.
     */
    internal suspend fun pageList(id: Long, fresh: Boolean = true, awaitCount: Boolean = true, private: Boolean = false, background: Boolean = false): List<JsonObject> {
        val (source, chapter, known) = db.readPage { c ->
            c.prepareStatement(
                """SELECT m.source_id, ch.remote_url, ch.remote_name, ch.remote_chapter_number, ch.remote_scanlator, ch.remote_date_upload,
                          ch.remote_memo, ch.page_count
                   FROM chapter ch JOIN manga m ON m.id = ch.manga_id WHERE ch.id = ?""",
            ).use { p ->
                p.setLong(1, id)
                p.executeQuery().use { r ->
                    if (!r.next()) throw ApiError(Kind.notFound, "There is no chapter $id.")
                    Listed(
                        r.getLong(1).toString(),
                        buildJsonObject {
                            put("url", r.getString(2)); put("name", r.getString(3)); put("chapterNumber", r.getDouble(4))
                            put("scanlator", r.getString(5)); put("dateUpload", r.getLong(6)); put("memo", Json.parseToJsonElement(r.getString(7)))
                        },
                        r.getInt(8),
                    )
                }
            }
        }
        if (!fresh) synchronized(pages) { pages[id] }?.let { return it }
        val list = call(buildJsonObject {
            put("op", "pages"); put("source", source); put("chapter", chapter)
            if (private) put("memory", true)
            if (background) put("background", true)
        }).jsonArray.map { it.jsonObject }
        synchronized(pages) { pages[id] = list }
        // Suwayomi's pageCount, which History and Up next show.
        if (list.size != known) {
            val store = suspend { db.run { c -> c.prepareStatement("UPDATE chapter SET page_count = ? WHERE id = ?").use { it.setInt(1, list.size); it.setLong(2, id); it.executeUpdate() } } }
            if (awaitCount) store() else this.background.launch { runCatching { store() }.onFailure { System.err.println("miharchy-core: page count of chapter $id: ${it.message}") } }
        }
        return list
    }

    /** A page from the chapter's .cbz when it is downloaded, else from the source. */
    private suspend fun page(chapter: Long, index: Int, private: Boolean, background: Boolean = false): Image {
        archive(chapter)?.let { file ->
            val bytes = withContext(Dispatchers.IO) { cbzPage(file, index) } ?: throw ApiError(Kind.notFound, "Chapter $chapter has no page $index.")
            return Image(bytes, sniff(bytes))
        }
        // Incognito: no fill, and one still running for the chapter read before writes no more.
        if (private) {
            fill.stop()
            return fetchPage(chapter, index, private = true, background = background)
        }
        if (background) {
            return fetchPage(chapter, index, private = false, background = true)
        }
        val image = fill.first { fetchPage(chapter, index) }
        // Not on the reader's time: the reply goes out first.
        this.background.launch {
            runCatching {
                val source = sourceOf(chapter)
                if (source == LOCAL_SOURCE) return@launch
                // A fresh list, when it replaced an expired one, is the cached one by now.
                val list = pageList(chapter, fresh = false, awaitCount = false, background = true)
                fill.from(PageFill.Chapter(chapter, list.size, { !pageCache.has(pageKey(source, list[it])) }) { fetchPage(chapter, it, background = true).bytes.size }, index)
            }
        }
        return image
    }

    private suspend fun sourceOf(chapter: Long): String = db.readPage { c ->
        c.query("SELECT m.source_id FROM chapter ch JOIN manga m ON m.id = ch.manga_id WHERE ch.id = ?", chapter) { it.getLong(1).toString() }.firstOrNull()
    } ?: throw ApiError(Kind.notFound, "There is no chapter $chapter.")

    /** A page's name in the cache: its source and its entry in the page list, so new image URLs are new pages. */
    private fun pageKey(source: String, page: JsonObject) = sha1("$source $page")

    /** A page from the source, kept in the page cache; a [private] one stays in memory only. */
    private suspend fun fetchPage(chapter: Long, index: Int, private: Boolean = false, background: Boolean = false): Image = listed(chapter, index, private, background) { source, page ->
        if (source == LOCAL_SOURCE) {
            val bytes = local.page(page.s("url").orEmpty(), page.s("imageUrl").orEmpty())
            return@listed Image(bytes, sniff(bytes))
        }
        val key = pageKey(source, page)
        val fetch: suspend () -> ByteArray = { download(pageRequest(source, page, private, background)).bytes }
        val bytes = if (private) pageCache.unkept(key, fetch) else try {
            pageCache.page(key, fetch)
        } catch (e: ApiError) {
            // A visible read that joined an in-flight background preload must retry interactively rather than fail on verification.
            if (!background && e.kind == Kind.verification) pageCache.page(key, fetch) else throw e
        }
        Image(bytes, sniff(bytes))
    }

    /**
     * A page for the downloader, in a temporary file the caller deletes: several chapters hold several pages each, and core's heap
     * is small. The page cache answers first and never gets the page: a long queue would push out the chapters being read.
     */
    internal suspend fun pageFile(chapter: Long, index: Int): File = listed(chapter, index, background = true) { source, page ->
        // Written with no suspension after it, so a cancel cannot lose the file on its way to the caller.
        withContext(Dispatchers.IO) { pageCache.get(pageKey(source, page)) }?.let { bytes ->
            val file = File.createTempFile("img", ".bin", pageFiles.toFile())
            try { file.apply { writeBytes(bytes) } } catch (e: Throwable) { file.delete(); throw e }
        }
            ?: File(host.call(pageRequest(source, page, background = true)).jsonPrimitive.content)
    }

    private fun pageRequest(source: String, page: JsonObject, private: Boolean = false, background: Boolean = false) =
        buildJsonObject { put("op", "download"); put("source", source); put("page", page); if (private) put("memory", true); if (background) put("background", true) }

    /** [fetch] on the page's entry in the cached list, and once more on a fresh list when it fails: the image URLs may have expired since. */
    private suspend fun <T> listed(chapter: Long, index: Int, private: Boolean = false, background: Boolean = false, fetch: suspend (String, JsonObject) -> T): T {
        suspend fun from(list: List<JsonObject>) =
            fetch(sourceOf(chapter), list.getOrNull(index) ?: throw ApiError(Kind.notFound, "Chapter $chapter has no page $index."))
        val list = pageList(chapter, fresh = false, awaitCount = false, private = private, background = background)
        return try {
            from(list)
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            val fresh = pageList(chapter, awaitCount = false, private = private, background = background)
            if (fresh == list) throw e
            from(fresh)
        }
    }

    /** A cover, cached in the data folder under its URL's hash, so a new cover URL fetches again. */
    private suspend fun cover(id: Long): Image = readImage(coverFile(id))

    private suspend fun readImage(file: Path): Image {
        val bytes = withContext(Dispatchers.IO) { Files.readAllBytes(file) }
        return Image(bytes, sniff(bytes))
    }

    /**
     * The original cover's file: the custom cover when one is set, else the source's; a cover not on disk is fetched and written first.
     * [fresh] fetches the source's cover again even when it is on disk, and leaves a custom cover alone; the old file stays until the new one is in.
     */
    private suspend fun coverFile(id: Long, fresh: Boolean = false, background: Boolean = false): Path {
        if (!fresh) customCover(covers, id).let { if (withContext(Dispatchers.IO) { Files.isRegularFile(it) }) return it }
        val row = db.run { c -> row(c, id) }
        val url = row.fields.s("thumbnailUrl") ?: throw ApiError(Kind.notFound, "Manga $id has no cover.")
        val file = covers.resolve("$id-${sha1(url).take(16)}")
        if (!fresh && withContext(Dispatchers.IO) { Files.exists(file) }) return file
        val image = if (row.source.toString() == LOCAL_SOURCE) {
            val bytes = try { local.image(url) } catch (e: ApiError) { local.coverOf(row.fields.s("url").orEmpty())?.let { local.image(it) } ?: throw e }
            Image(bytes, sniff(bytes))
        } else download(buildJsonObject { put("op", "download"); put("source", row.source.toString()); put("url", url); if (background) put("background", true) })
        // An error page must not stay cached under this cover's URL.
        if (!image.contentType.startsWith("image/")) throw ApiError(Kind.source, "The cover of manga $id is not an image.")
        withContext(Dispatchers.IO) {
            dropCovers(covers, id)
            val part = covers.resolve("$id.part")
            Files.write(part, image.bytes)
            Files.move(part, file, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
        }
        return file
    }

    /** Kept beside the original under the same "$id-" prefix, so a new original drops it too. */
    private suspend fun coverThumb(id: Long, asked: Int, background: Boolean = false): Image {
        val width = thumbWidth(asked)
        val url = db.run { c -> row(c, id) }.fields.s("thumbnailUrl")
        val tag = withContext(Dispatchers.IO) { coverTag(covers, id, url) } ?: throw ApiError(Kind.notFound, "Manga $id has no cover.")
        val file = covers.resolve("$id-$tag-w$width")
        withContext(Dispatchers.IO) { if (Files.exists(file)) Files.readAllBytes(file) else null }?.let { return Image(it, sniff(it)) }
        val original = coverFile(id, background = background)
        val bytes = shrink(original, file, width) ?: return readImage(original)
        return Image(bytes, sniff(bytes))
    }

    // A decode holds a whole cover outside the heap: a grid asking for hundreds at once took core past 1 GB. Two threads of
    // their own, not two permits on the IO pool: glibc keeps the buffers a thread freed in that thread's own malloc arena,
    // so decodes spread over the pool's 64 threads left every arena holding its share.
    private val shrinking = Executors.newFixedThreadPool(2) { Thread(it, "shrink").apply { isDaemon = true } }.asCoroutineDispatcher()

    private suspend fun shrink(original: Path, file: Path, width: Int): ByteArray? = withContext(shrinking) {
        if (Files.exists(file)) return@withContext Files.readAllBytes(file)
        val bytes = thumbnail(original, width) ?: return@withContext null
        val part = Files.createTempFile(covers, "thumb-", ".part")
        Files.write(part, bytes)
        Files.move(part, file, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
        bytes
    }

    /**
     * Shrinks every cover already on disk that has no grid file yet, one at a time, so a library scrolls on small
     * files from its first look. A cover not on disk is left alone: fetching it is the grid's call. Each cover waits
     * for [quiet], so the shrinking never competes with a request.
     */
    suspend fun shrinkCovers(quiet: suspend () -> Unit = {}) {
        val originals = withContext(Dispatchers.IO) {
            Files.list(covers).use { s -> s.map { it.fileName.toString() }.filter { ORIGINAL.matches(it) }.toList() }
        }
        for (name in originals) {
            quiet()
            val file = covers.resolve("$name-w$THUMB_GRID")
            if (withContext(Dispatchers.IO) { Files.exists(file) }) continue
            shrink(covers.resolve(name), file, THUMB_GRID)
        }
    }

    /**
     * Sets the image file at [path] as the manga's cover (#437), as Mihon's "Edit cover" does. Core reads the file now, so
     * the file may move or go afterwards. A new name for its grid file, and a new cover URL, keep every image cache fresh.
     */
    private suspend fun setCover(id: Long, path: String): JsonObject {
        db.run { c -> row(c, id) }
        val file = try { Path.of(path) } catch (e: java.nio.file.InvalidPathException) { null }
        if (file == null || !file.isAbsolute) throw ApiError(Kind.invalid, "The cover must be an absolute path to an image file.")
        val bytes = withContext(Dispatchers.IO) {
            if (!Files.isRegularFile(file) || !Files.isReadable(file)) throw ApiError(Kind.invalid, "$path is not a file core can read.")
            if (Files.size(file) > CUSTOM_COVER_MAX) throw ApiError(Kind.invalid, "$path is over ${CUSTOM_COVER_MAX shr 20} MB.")
            Files.readAllBytes(file)
        }
        if (!sniff(bytes).startsWith("image/")) throw ApiError(Kind.invalid, "$path is not an image.")
        withContext(Dispatchers.IO) {
            val custom = customCover(covers, id)
            ownerOnlyDir(custom.parent)
            // Its own temporary file, so two sets at once never write into one.
            val part = Files.createTempFile(custom.parent, "$id-", ".part")
            Files.write(part, bytes)
            dropCovers(covers, id, custom = true)
            Files.move(part, custom, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
        }
        makeGrid(id)
        return buildJsonObject { put("manga", detail(id)) }
    }

    /**
     * Mihon's "Refresh library covers" (#450): fetches every library manga's source cover again and remakes its grid file, and
     * answers `{ refreshed, failed }`. Downloads and custom covers stay; a cover that fails to fetch keeps its old file.
     */
    private suspend fun refreshCovers(): JsonObject {
        val ids = db.run { c -> c.query("SELECT id FROM manga WHERE user_favorite_at IS NOT NULL AND remote_cover IS NOT NULL ORDER BY id") { it.getLong(1) } }
        var refreshed = 0
        // ponytail: one cover at a time; fetch per source in parallel, as the library update does, if a big library waits too long.
        for (id in ids) {
            try {
                coverFile(id, fresh = true, background = true)
                refreshed++
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                continue
            }
            makeGrid(id, background = true)
        }
        return buildJsonObject { put("refreshed", refreshed); put("failed", ids.size - refreshed) }
    }

    /** Drops the custom cover, so the source's shows again, with its grid file. */
    private suspend fun resetCover(id: Long): JsonObject {
        db.run { c -> row(c, id) }
        withContext(Dispatchers.IO) {
            Files.deleteIfExists(customCover(covers, id))
            dropCovers(covers, id, custom = true)
        }
        makeGrid(id)
        return buildJsonObject { put("manga", detail(id)) }
    }

    /** The grid file of the cover the manga shows now. A source that fails to send its cover leaves that to the grid's next request. */
    private suspend fun makeGrid(id: Long, background: Boolean = false) {
        try { coverThumb(id, THUMB_GRID, background = background) } catch (e: CancellationException) { throw e } catch (e: Exception) { }
    }

    /** The host writes the image to a temporary file; core reads it and deletes it. With "memory" it replies the bytes. */
    private suspend fun download(req: JsonObject): Image {
        val reply = host.call(req).jsonPrimitive.content
        if ("memory" in req) return Base64.getDecoder().decode(reply).let { Image(it, sniff(it)) }
        val path = reply
        return withContext(Dispatchers.IO) {
            val file = File(path)
            try {
                val bytes = file.readBytes()
                Image(bytes, sniff(bytes))
            } finally {
                file.delete()
            }
        }
    }
}

/** The content type, from the first bytes, because the host keeps only the bytes. */
fun sniff(b: ByteArray): String {
    fun at(i: Int, vararg v: Int) = b.size >= i + v.size && v.indices.all { b[i + it] == v[it].toByte() }
    return when {
        at(0, 0xFF, 0xD8, 0xFF) -> "image/jpeg"
        at(0, 0x89, 0x50, 0x4E, 0x47) -> "image/png"
        at(0, 0x47, 0x49, 0x46, 0x38) -> "image/gif"
        at(0, 0x52, 0x49, 0x46, 0x46) && at(8, 0x57, 0x45, 0x42, 0x50) -> "image/webp"
        at(4, 0x66, 0x74, 0x79, 0x70) && (at(8, 0x61, 0x76, 0x69, 0x66) || at(8, 0x61, 0x76, 0x69, 0x73)) -> "image/avif"
        at(0, 0xFF, 0x0A) || at(4, 0x4A, 0x58, 0x4C, 0x20) -> "image/jxl"
        else -> "application/octet-stream"
    }
}

/** A cached original cover: "<manga>-<first 16 hex of the URL's sha1>". */
private val ORIGINAL = Regex("""\d+-[0-9a-f]{16}""")

/** The cover's 512 px grid file in [covers], made by Browse.shrinkCovers, a custom cover's set, or the grid's first request; [tag] is [coverTag]'s. */
internal fun gridCover(covers: Path, id: Long, tag: String): Path = covers.resolve("$id-$tag-w$THUMB_GRID")

internal const val CUSTOM = "custom"
private const val CUSTOM_COVER_MAX = 32L shl 20

/** A manga's custom cover (#437), in covers/custom/ as Mihon keeps it: a cache clear and a new source cover leave it. */
internal fun customCover(covers: Path, id: Long): Path = covers.resolve(CUSTOM).resolve(id.toString())

/** Deletes the source's cover files in [covers]; [custom] picks the custom cover's grid and wider files instead. */
internal fun dropCovers(covers: Path, id: Long, custom: Boolean = false) = Files.list(covers).use { s ->
    s.filter { it.fileName.toString().let { n -> n.startsWith("$id-") && n.startsWith("$id-$CUSTOM") == custom } }.toList()
}.forEach(Files::deleteIfExists)

/**
 * What names a manga's cover files in [covers]: "custom<time>" while a custom cover is set, so each one set has new names,
 * else the first 16 hex of the source cover URL's sha1; null with neither.
 */
internal fun coverTag(covers: Path?, id: Long, url: String?): String? =
    covers?.let { runCatching { CUSTOM + Files.getLastModifiedTime(customCover(it, id)).to(java.util.concurrent.TimeUnit.NANOSECONDS) }.getOrNull() } ?: url?.let { sha1(it).take(16) }

/** The cover route the window loads; a custom cover's time is in the query, so no image cache shows an older one. */
internal fun coverRoute(tag: String?, id: Long): String? = tag?.let { if (it.startsWith(CUSTOM)) "/api/cover/$id?v=${it.removePrefix(CUSTOM)}" else "/api/cover/$id" }

private fun sha1(s: String) = MessageDigest.getInstance("SHA-1").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }

/**
 * The cookies of [site]'s registrable domain (site.com for www.site.com, so auth.site.com counts too) as
 * (a URL on the cookie's own domain, its Set-Cookie value). A third party's cookie, or one okhttp refuses, is left out.
 */
internal fun webCookies(site: HttpUrl, cookies: List<JsonObject>): List<Pair<String, String>> {
    val registrable = site.topPrivateDomain() ?: site.host
    return cookies.mapNotNull { c ->
        runCatching {
            val raw = c.s("domain") ?: site.host
            val domain = raw.trimStart('.').lowercase()
            if (domain != registrable && !domain.endsWith(".$registrable")) return@mapNotNull null
            val b = okhttp3.Cookie.Builder().name(c.s("name")!!).value(c.s("value")!!).path(c.s("path") ?: "/")
            if (raw.startsWith(".")) b.domain(domain) else b.hostOnlyDomain(domain)
            // No expires: a session cookie, which the host keeps for this core run only.
            (c["expires"] as? JsonPrimitive)?.doubleOrNull?.let { b.expiresAt(it.toLong()) }
            if ((c["secure"] as? JsonPrimitive)?.booleanOrNull == true) b.secure()
            if ((c["httpOnly"] as? JsonPrimitive)?.booleanOrNull == true) b.httpOnly()
            HttpUrl.Builder().scheme("https").host(domain).build().toString() to b.build().toString()
        }.getOrNull()
    }
}

private fun op(name: String, source: String) = buildJsonObject { put("op", name); put("source", source) }

private fun JsonObject.s(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content

private fun JsonObject.source(): String = (this["source"] as? JsonPrimitive)?.content?.takeIf { it.toLongOrNull() != null }
    ?: throw ApiError(Kind.invalid, "The request needs source, a source id.")

private fun JsonObject.text(k: String): String = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
    ?: throw ApiError(Kind.invalid, "The request needs the string $k.")

/** A request no one waits for: a source that asks for a human check fails with [Kind.verification] and opens no window. */
private fun JsonObject.background(): Boolean = (this["background"] as? JsonPrimitive)?.booleanOrNull == true

private fun JsonObject.id(k: String): Long = (this[k] as? JsonPrimitive)?.longOrNull
    ?: throw ApiError(Kind.invalid, "The request needs $k, a number.")

/** Runs [block] in one transaction on the database thread. */
fun <T> Connection.transaction(block: () -> T): T {
    autoCommit = false
    try {
        return block().also { commit() }
    } catch (e: Throwable) {
        rollback()
        throw e
    } finally {
        autoCommit = true
    }
}
