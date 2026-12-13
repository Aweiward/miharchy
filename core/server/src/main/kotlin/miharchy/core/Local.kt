package miharchy.core

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import org.jsoup.Jsoup
import org.jsoup.nodes.Element
import org.jsoup.parser.Parser
import org.xml.sax.helpers.DefaultHandler
import tachiyomi.domain.chapter.service.ChapterRecognition
import java.io.ByteArrayInputStream
import java.io.IOException
import java.nio.file.Files
import java.nio.file.Path
import java.sql.Connection
import java.util.zip.ZipFile
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.io.path.extension
import kotlin.io.path.isDirectory
import kotlin.io.path.isRegularFile
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlin.io.path.nameWithoutExtension

/** Mihon's id for the local source. */
const val LOCAL_SOURCE = "0"

/** The local source as `source.list` shows it, with the fields the extension sources carry. */
val LOCAL_SOURCE_JSON: JsonObject = buildJsonObject {
    put("id", LOCAL_SOURCE); put("displayName", "Local source"); put("name", "Local source"); put("lang", "other")
    put("iconUrl", JsonNull); put("contentWarning", "SAFE"); put("supportsLatest", true); put("isConfigurable", false)
}

/** The folder the `localSourcePath` setting names, or [default] when it is blank. */
fun localFolder(c: Connection, default: Path): Path =
    setting(c, "localSourcePath").content.takeIf { it.isNotEmpty() }?.let { runCatching { Path.of(it) }.getOrNull() } ?: default

/**
 * Mihon's local source (#374), source 0: a folder per manga directly under the local folder, whose url is the folder name;
 * a chapter is a sub-folder of images or an archive in it (`.cbz`, `.zip`, `.cbr`, `.rar`, `.cb7`, `.7z`, `.epub`), whose url is `<folder>/<file>`, so backups and
 * the phone sync match Mihon's. An archive core cannot read stays in the chapter list, its name carrying the reason (#436). [handle] answers the host's JSON ops. [folder] is read on each call, so a changed setting works
 * at once. Core never writes here. Every url is untrusted: it comes from backups and the sync.
 */
class Local(val folder: suspend () -> Path) {
    private val byTitle = compareBy<Path, String>(NATURAL) { it.name }

    suspend fun handle(req: JsonObject): JsonElement = withContext(Dispatchers.IO) {
        try {
            val root = folder()
            when (val op = (req["op"] as? JsonPrimitive)?.content) {
                "popular" -> listing(root, req, null, byTitle)
                "latest" -> listing(root, req, null, compareByDescending<Path> { mtime(it) })
                "search" -> listing(root, req, (req["query"] as? JsonPrimitive)?.contentOrNull.orEmpty(), byTitle)
                "filters", "settings" -> JsonArray(emptyList())
                "urls" -> buildJsonObject {
                    put("manga", JsonNull)
                    put("chapters", JsonArray(req["chapters"]?.jsonArray.orEmpty().map { JsonNull }))
                }
                "update" -> update(root, req["manga"]!!.jsonObject)
                "pages" -> pages(root, (req["chapter"]!!.jsonObject["url"] as JsonPrimitive).content)
                else -> throw ApiError(Kind.invalid, "The local source has no \"$op\".")
            }
        } catch (e: IOException) {
            throw ApiError(Kind.source, "${e::class.java.simpleName}: ${e.message}")
        }
    }

    /** Whether the manga's folder is there, for the library update to skip a manga it cannot rescan. */
    suspend fun exists(url: String): Boolean = withContext(Dispatchers.IO) { runCatching { mangaDir(folder(), url) }.isSuccess }

    /** The cover a manga's folder has now, for a stored cover string from elsewhere (the phone's sync) that is no path here. */
    suspend fun coverOf(url: String): String? = withContext(Dispatchers.IO) { runCatching { cover(mangaDir(folder(), url)) }.getOrNull() }

    /** The bytes of a cover, from its stored url (see [cover]), or of a page: the chapter's url and the page's `imageUrl`. */
    suspend fun image(url: String): ByteArray = withContext(Dispatchers.IO) {
        val root = folder()
        val parts = url.substringBeforeLast('?').split('/')
        when {
            parts.size == 2 && isPageName(parts[1]) -> {
                val file = inside(root, url.substringBeforeLast('?'))
                if (!file.isRegularFile()) throw ApiError(Kind.notFound, "There is no cover $url.")
                Files.readAllBytes(file)
            }
            parts.size > 2 -> pageBytes(root, "${parts[0]}/${parts[1]}", parts.drop(2).joinToString("/"))
            else -> throw ApiError(Kind.notFound, "There is no cover $url.")
        }
    }

    suspend fun page(chapter: String, entry: String): ByteArray = withContext(Dispatchers.IO) { pageBytes(folder(), chapter, entry) }

    // ponytail: every listed manga without a cover file opens its oldest chapter's zip; a cache if a big library is slow.
    private fun listing(root: Path, req: JsonObject, query: String?, order: Comparator<Path>): JsonObject {
        val page = (req["page"] as? JsonPrimitive)?.intOrNull ?: 1
        val found = if (page > 1 || !root.isDirectory()) emptyList() else root.listDirectoryEntries()
            .filter { it.isDirectory() && !it.name.startsWith(".") && (query.isNullOrBlank() || it.name.contains(query, ignoreCase = true)) }
            .sortedWith(order)
        return buildJsonObject {
            put("mangas", JsonArray(found.map { dir ->
                buildJsonObject { put("url", dir.name); put("title", dir.name); put("thumbnailUrl", cover(dir)) }
            }))
            put("hasNextPage", false)
        }
    }

    private fun mangaDir(root: Path, url: String): Path {
        if (url.isEmpty() || '/' in url || url == "." || url == "..") throw ApiError(Kind.invalid, "\"$url\" is not a local manga folder name.")
        val dir = inside(root, url)
        if (!dir.isDirectory()) throw ApiError(Kind.notFound, "The folder $url is not in the local manga folder $root.")
        return dir
    }

    /** A chapter's path: exactly `<folder>/<file>`. */
    private fun chapterPath(root: Path, url: String): Path {
        val parts = url.split('/')
        if (parts.size != 2 || parts.any { it.isEmpty() || it == "." || it == ".." }) throw ApiError(Kind.invalid, "\"$url\" is not a local chapter.")
        val path = inside(root, url)
        if (!Files.exists(path)) throw ApiError(Kind.notFound, "The chapter $url is not in the local manga folder $root.")
        return path
    }

    private fun chapterFiles(dir: Path): List<Path> = dir.listDirectoryEntries().filter {
        !it.name.startsWith(".") && (it.isDirectory() || it.isRegularFile() && it.extension.lowercase() in ARCHIVES)
    }

    private fun mtime(p: Path) = Files.getLastModifiedTime(p).toMillis()

    /**
     * `<rel path>?<mtime>` of `cover.*`, else `<chapter url>/<entry>?<mtime>` of the oldest chapter's first page. The mtime
     * makes a changed cover a new url, so Browse fetches it again.
     */
    private fun cover(dir: Path): String? = try { findCover(dir) } catch (e: IOException) { null } // a half-copied archive has no cover, and never fails a listing

    private fun findCover(dir: Path): String? {
        val file = dir.listDirectoryEntries().firstOrNull { it.isRegularFile() && it.nameWithoutExtension.equals("cover", ignoreCase = true) && isPageName(it.name) }
        if (file != null) return "${dir.name}/${file.name}?${mtime(file)}"
        val chapter = chapterFiles(dir).minWithOrNull { a, b -> NATURAL.compare(a.name, b.name) } ?: return null
        val entry = pageNames(chapter).firstOrNull() ?: return null
        return "${dir.name}/${chapter.name}/$entry?${mtime(if (chapter.isDirectory()) chapter.resolve(entry) else chapter)}"
    }

    private fun pageNames(chapter: Path): List<String> =
        if (chapter.isDirectory()) chapter.listDirectoryEntries().filter { it.isRegularFile() && isPageName(it.name) && !it.name.startsWith(".") }.map { it.name }.sortedWith(NATURAL)
        else archivePages(chapter)

    private fun pages(root: Path, chapterUrl: String): JsonArray = JsonArray(pageNames(chapterPath(root, chapterUrl)).mapIndexed { i, name ->
        buildJsonObject { put("index", i); put("url", chapterUrl); put("imageUrl", name) }
    })

    private fun pageBytes(root: Path, chapterUrl: String, entry: String): ByteArray {
        val chapter = chapterPath(root, chapterUrl)
        if (!isPageName(entry)) throw ApiError(Kind.notFound, "$entry is not a page.")
        if (chapter.isDirectory()) {
            val file = inside(chapter, entry)
            if (!file.isRegularFile()) throw ApiError(Kind.notFound, "The chapter $chapterUrl has no page $entry.")
            return Files.readAllBytes(file)
        }
        val bytes = entryBytes(chapter, entry, PAGE_BYTES + 1) ?: throw ApiError(Kind.notFound, "The chapter $chapterUrl has no page $entry.")
        if (bytes.size > PAGE_BYTES) throw ApiError(Kind.source, "The page $entry of $chapterUrl is larger than ${PAGE_BYTES shr 20} MiB.")
        return bytes
    }

    private fun update(root: Path, manga: JsonObject): JsonObject {
        val url = (manga["url"] as? JsonPrimitive)?.content.orEmpty()
        val dir = mangaDir(root, url)
        val info = readXml(dir.resolve("ComicInfo.xml"))
        val json = runCatching { Json.parseToJsonElement(Files.readString(dir.resolve("details.json"))).jsonObject }.getOrNull()
        fun text(k: String) = (json?.get(k) as? JsonPrimitive)?.contentOrNull?.trim()?.takeIf { it.isNotEmpty() }
        // Mihon's `copyFromComicInfo`: the genres from three fields, the artist from five.
        fun joined(vararg keys: String) = keys.mapNotNull { info?.get(it) }.flatMap { it.split(", ") }.map { it.trim() }.filter { it.isNotEmpty() }.distinct()
            .joinToString(", ").takeIf { it.isNotEmpty() }
        val genre = joined("Genre", "Tags", "Categories") ?: (json?.get("genre") as? JsonArray)?.joinToString(",") { it.jsonPrimitive.content } ?: text("genre")
        val title = info?.get("Series") ?: text("title") ?: dir.name
        val status = STATUSES[info?.get("PublishingStatusTachiyomi")] ?: (json?.get("status") as? JsonPrimitive)?.intOrNull ?: 0
        return buildJsonObject {
            put("manga", buildJsonObject {
                put("url", url); put("title", title)
                put("author", info?.get("Writer") ?: text("author")); put("artist", joined("Penciller", "Inker", "Colorist", "Letterer", "CoverArtist") ?: text("artist"))
                put("description", info?.get("Summary") ?: text("description"))
                put("genre", genre?.split(',')?.map { it.trim() }?.filter { it.isNotEmpty() }?.joinToString(", "))
                put("status", status); put("updateStrategy", "ALWAYS_UPDATE"); put("initialized", true)
                put("thumbnailUrl", cover(dir))
            })
            put("chapters", JsonArray(chapters(dir, title)))
        }
    }

    /**
     * Mihon's `getChapterList`: the name in natural order, descending. A chapter's ComicInfo gives its title, number,
     * scanlator (Translator) and date (Year, Month, Day); else the file's name and mtime. An archive whose first page core
     * cannot read keeps its place, with the reason after its name.
     */
    private fun chapters(dir: Path, title: String): List<JsonObject> {
        class Chapter(val file: Path, val name: String, val given: Double?, val scanlator: String?, val date: Long, val unreadable: String?)
        val found = chapterFiles(dir).map { f ->
            val info = if (f.isDirectory()) null else readXml(f)
            Chapter(
                f, info?.get("Title") ?: if (f.isDirectory()) f.name else f.nameWithoutExtension, info?.get("Number")?.toDoubleOrNull(),
                info?.get("Translator"), info?.let(::comicInfoDate) ?: mtime(f), if (f.isDirectory()) null else unreadable(f),
            )
        }.sortedWith { a, b -> NATURAL.compare(b.name, a.name) }
        val numbers = ChapterRecognition.parseChapterNumbers(title, found.map { ChapterRecognition.Chapter(it.name, it.given ?: -1.0) })
            .map { n -> n.chapter?.let(ChapterRecognition::toDouble) ?: -1.0 }
        return found.mapIndexed { i, c ->
            buildJsonObject {
                put("url", "${dir.name}/${c.file.name}"); put("name", c.unreadable?.let { "${c.name} — unreadable: $it" } ?: c.name); put("chapterNumber", c.given ?: numbers[i])
                put("scanlator", c.scanlator); put("dateUpload", c.date); put("memo", JsonObject(emptyMap()))
            }
        }
    }

    /** Why core cannot show [file]'s pages, or null when it can read its first one: one byte of it proves that, so a huge page costs nothing. */
    private fun unreadable(file: Path): String? = try {
        val first = archivePages(file).firstOrNull()
        if (first == null) "it has no pages." else if (entryBytes(file, first, 1) == null) "its first page is missing." else null
    } catch (e: Exception) {
        if (e is java.util.zip.ZipException && "encrypted" in e.message.orEmpty()) PROTECTED else reason(e)
    }

    /** Mihon's rule: only with a year; a missing month or day is 1. The start of that day here. */
    private fun comicInfoDate(info: Map<String, String>): Long? {
        val year = info["Year"]?.toIntOrNull()?.takeIf { it > 0 } ?: return null
        val month = (info["Month"]?.toIntOrNull() ?: 1).coerceIn(1, 12)
        val day = (info["Day"]?.toIntOrNull() ?: 1).coerceIn(1, 31)
        return runCatching { java.time.LocalDate.of(year, month, day).atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli() }.getOrNull()
    }

    /** `ComicInfo.xml` in a folder, or inside an archive, as element name to text; null when it is missing or broken. */
    private fun readXml(file: Path): Map<String, String>? = try {
        val bytes = if (file.extension.lowercase() in ARCHIVES) entryBytes(file, "ComicInfo.xml", XML_BYTES)
        else if (file.isRegularFile()) Files.newInputStream(file).use { it.readNBytes(XML_BYTES) } else null
        bytes?.let(::parseXml)
    } catch (e: Exception) {
        null
    }

    private fun parseXml(bytes: ByteArray): Map<String, String> {
        val factory = DocumentBuilderFactory.newInstance().apply {
            // A DOCTYPE is the way in for entities, so a file with one is broken here.
            setFeature("http://apache.org/xml/features/disallow-doctype-decl", true)
            isXIncludeAware = false; isExpandEntityReferences = false
        }
        val root = factory.newDocumentBuilder().apply { setErrorHandler(DefaultHandler()) }.parse(ByteArrayInputStream(bytes)).documentElement
        val out = mutableMapOf<String, String>()
        for (i in 0 until root.childNodes.length) {
            val n = root.childNodes.item(i)
            // Mihon writes its own field with a prefix (ty:PublishingStatusTachiyomi): the local name is the key.
            if (n.nodeType == org.w3c.dom.Node.ELEMENT_NODE) n.textContent.trim().takeIf { it.isNotEmpty() }?.let { out.putIfAbsent(n.nodeName.substringAfter(':'), it) }
        }
        return out
    }

    private companion object {
        const val XML_BYTES = 1 shl 20
        /** Mihon's `ComicInfoPublishingStatus`. */
        val STATUSES = mapOf("Ongoing" to 1, "Completed" to 2, "Licensed" to 3, "Publishing finished" to 4, "Cancelled" to 5, "On hiatus" to 6)
    }
}

/** The chapter archives: `.cbz`, `.zip` and `.epub` read with Java's zip reader, [TAR_READ] with bsdtar (libarchive), which reads RAR4, RAR5 and 7z. */
private val TAR_READ = setOf("cbr", "rar", "cb7", "7z")
private val ARCHIVES = setOf("cbz", "zip", "epub") + TAR_READ
private const val PROTECTED = "the archive is password-protected."

/** The most core buffers of a page it serves (a bomb stops here), of an archive's file listing, and of bsdtar's stderr. */
internal const val PAGE_BYTES = 64 shl 20
internal const val LIST_BYTES = 4 shl 20
internal const val ERR_BYTES = 64 shl 10

/** An archive's pages in reading order: an EPUB's by its spine, any other's by name in natural order. */
private fun archivePages(file: Path): List<String> = when (file.extension.lowercase()) {
    "epub" -> ZipFile(file.toFile()).use { z -> epubPages(z).ifEmpty { pageEntries(z) } }
    in TAR_READ -> pageOrder(String(bsdtarList(file), Charsets.UTF_8).lineSequence())
    else -> cbzPages(file)
}

/** One entry's bytes, at most [limit] of them, or null when the archive has no such file. */
private fun entryBytes(file: Path, entry: String, limit: Int): ByteArray? =
    if (file.extension.lowercase() in TAR_READ) bsdtar(file, entry, limit)
    else ZipFile(file.toFile()).use { z -> z.getEntry(entry)?.takeIf { !it.isDirectory }?.let { e -> z.getInputStream(e).use { it.readNBytes(limit) } } }

/**
 * An EPUB's images in spine order: `META-INF/container.xml` names the OPF, whose spine lists manifest items; an item is
 * an image, or an XHTML page whose `<img>` or SVG `<image>` names one. Only entries the zip has count; jsoup's XML
 * parser expands no entities.
 */
private fun epubPages(z: ZipFile): List<String> {
    fun doc(name: String) = z.getEntry(name)?.let { e -> z.getInputStream(e).use { Jsoup.parse(String(it.readNBytes(1 shl 20), Charsets.UTF_8), "", Parser.xmlParser()) } }
    // A prefixed OPF (`<opf:item>`) names its tags with the prefix.
    fun Element.all(tag: String) = getAllElements().filter { it.tagName().substringAfter(':').equals(tag, ignoreCase = true) }
    val opf = doc("META-INF/container.xml")?.all("rootfile")?.firstOrNull()?.attr("full-path")?.takeIf { it.isNotEmpty() } ?: return emptyList()
    val pkg = doc(opf) ?: return emptyList()
    val items = pkg.all("item").associate { it.attr("id") to epubPath(opf, it.attr("href")) }
    return pkg.all("itemref").mapNotNull { items[it.attr("idref")] }.flatMap { item ->
        if (isPageName(item)) listOf(item)
        else doc(item)?.let { page -> page.all("img").map { it.attr("src") } + page.all("image").map { it.attr("xlink:href").ifEmpty { it.attr("href") } } }
            .orEmpty().filter { it.isNotEmpty() }.map { epubPath(item, it) }
    }.filter { isPageName(it) && z.getEntry(it)?.isDirectory == false }.distinct()
}

/** An EPUB href, relative to the entry [from] that holds it, as a zip entry name. */
private fun epubPath(from: String, href: String): String {
    val rel = href.substringBefore('#').let { runCatching { java.net.URLDecoder.decode(it.replace("+", "%2B"), Charsets.UTF_8) }.getOrDefault(it) }
    val parts = ArrayDeque<String>()
    for (s in ((if (rel.startsWith("/")) "" else from.substringBeforeLast('/', "")) + "/" + rel).split('/')) when (s) {
        "", "." -> {}
        ".." -> parts.removeLastOrNull()
        else -> parts.addLast(s)
    }
    return parts.joinToString("/")
}

/**
 * bsdtar's listing of [file] when [entry] is null, else that entry's bytes (at most [limit]), or null when it has none.
 * A fixed passphrase stops bsdtar from asking for one on the terminal: an encrypted archive fails at once. The entry is
 * a pattern to bsdtar, so its wildcards are escaped.
 */
private fun bsdtar(file: Path, entry: String?, limit: Int, errLimit: Int = ERR_BYTES): ByteArray? {
    val args = if (entry == null) listOf("-t") else listOf("-x", "-O", "-q")
    val escaped = entry?.replace(Regex("""[\\*?\[\]]""")) { "\\" + it.value }
    val p = try {
        // A UTF-8 locale, whatever core runs under: in the C locale bsdtar skips every non-ASCII name.
        ProcessBuilder(listOf("bsdtar") + args + listOf("--passphrase", "none", "-f", file.toString(), "--") + listOfNotNull(escaped))
            .apply { environment()["LC_ALL"] = "C.UTF-8" }.start()
    } catch (e: IOException) {
        throw IOException("reading .${file.extension} needs bsdtar (libarchive), which is not installed.")
    }
    // ponytail: one bsdtar per page, from the start of the archive; extract a chapter once to a cache if big RARs are slow.
    val kill = java.util.concurrent.CompletableFuture.delayedExecutor(60, java.util.concurrent.TimeUnit.SECONDS)
    kill.execute { p.destroyForcibly() }
    p.outputStream.close()
    val err = java.util.concurrent.CompletableFuture.supplyAsync { p.errorStream.use { String(drainCapped(it, errLimit), Charsets.UTF_8) } }
    val out: ByteArray
    val code: Int
    try {
        out = p.inputStream.use { it.readNBytes(limit) }
        // The limit is reached: stop bsdtar at once, whatever it still writes.
        if (out.size == limit) p.destroyForcibly()
        code = p.waitFor()
    } finally {
        p.destroyForcibly()
    }
    if (code == 0 || out.size == limit) return out
    val msg = err.get().lineSequence().map { it.removePrefix("bsdtar: ").trim() }.firstOrNull { it.isNotEmpty() && !it.startsWith("Error exit delayed") }
    return when {
        entry != null && msg?.endsWith("Not found in archive") == true -> null
        msg != null && "passphrase" in msg -> throw IOException(PROTECTED)
        else -> throw IOException(msg ?: "bsdtar stopped with exit code $code.")
    }
}

/** The first [limit] bytes of [s], then the rest read and dropped, so a writer on the other end never blocks on a full pipe. */
internal fun drainCapped(s: java.io.InputStream, limit: Int): ByteArray = s.readNBytes(limit).also { s.transferTo(java.io.OutputStream.nullOutputStream()) }

/** bsdtar's listing of [file], at most [limit] bytes: a longer one is an error, and bsdtar is stopped. */
internal fun bsdtarList(file: Path, limit: Int = LIST_BYTES): ByteArray {
    val out = bsdtar(file, null, limit + 1)!!
    if (out.size > limit) throw IOException("the archive lists more than ${limit shr 20} MiB of file names.")
    return out
}

/** Natural order, so "2.jpg" comes before "10.jpg": digit runs by value, other text without case; ties fall back to the plain order. */
val NATURAL: Comparator<String> = Comparator { a, b ->
    var i = 0
    var j = 0
    while (i < a.length && j < b.length) {
        if (a[i] in '0'..'9' && b[j] in '0'..'9') {
            val si = i
            val sj = j
            while (i < a.length && a[i] in '0'..'9') i++
            while (j < b.length && b[j] in '0'..'9') j++
            val x = a.substring(si, i).trimStart('0')
            val y = b.substring(sj, j).trimStart('0')
            val c = if (x.length != y.length) x.length.compareTo(y.length) else x.compareTo(y)
            if (c != 0) return@Comparator c
        } else {
            val c = a[i].lowercaseChar().compareTo(b[j].lowercaseChar())
            if (c != 0) return@Comparator c
            i++
            j++
        }
    }
    (a.length - i).compareTo(b.length - j).takeIf { it != 0 } ?: a.compareTo(b)
}
