import eu.kanade.tachiyomi.ui.library.LibraryItem
import eu.kanade.tachiyomi.ui.library.LibraryManga
import eu.kanade.tachiyomi.ui.library.Manga
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import mihon.domain.library.model.search.QueryNode
import mihon.feature.library.matches
import java.io.File
import kotlin.time.Instant

private fun JsonObject.text(key: String) = this[key]!!.jsonPrimitive.content
private fun JsonObject.number(key: String) = this[key]!!.jsonPrimitive.long

/** gen.js's library and queries in, one `[query, hits, hash]` per query out: what Mihon's own matching finds. */
fun main(args: Array<String>) {
    val input = Json.parseToJsonElement(File(args[0]).readText()).jsonObject
    val texts = input["texts"]!!.jsonObject
    val items = input["manga"]!!.jsonArray.map { element ->
        val m = element.jsonObject
        val t = texts[m.text("id")]!!.jsonObject
        LibraryItem(
            LibraryManga(
                Manga(
                    id = m.number("id"),
                    title = m.text("title"),
                    author = m.text("author").ifEmpty { null },
                    artist = m.text("artist").ifEmpty { null },
                    description = t.text("description").ifEmpty { null },
                    genre = m["genre"]!!.jsonArray.map { it.jsonPrimitive.content }.ifEmpty { null },
                    source = m.text("sourceId").toLong(),
                    notes = t.text("notes"),
                    favoriteAt = m.number("added").takeIf { it > 0 }?.let { Instant.fromEpochSeconds(it) },
                    fetchInterval = t.number("fetchInterval").toInt(),
                    nextUpdate = t["nextUpdate"]!!.takeIf { it != JsonNull }?.let { Instant.fromEpochMilliseconds(it.jsonPrimitive.long) },
                ),
                readCount = m.number("read"),
                totalChapters = m.number("total"),
            ),
            unreadCount = m.number("unread"),
            sourceName = m.text("sourceName"),
            sourceLanguage = m.text("lang"),
        )
    }
    val rows = input["queries"]!!.jsonArray.map { it.jsonPrimitive.content }.map { query ->
        // LibraryViewModel: an empty query filters nothing.
        val found = if (query.isEmpty()) items else QueryNode.from(query).let { node -> items.filter { node.matches(it) } }
        val ids = found.joinToString(",") { it.libraryManga.manga.id.toString() }
        var hash = 0x811c9dc5.toInt()
        for (c in ids) hash = (hash xor c.code) * 0x01000193
        "[${Json.encodeToString(kotlinx.serialization.serializer<String>(), query)},${found.size},${hash.toUInt()}]"
    }
    File(args[1]).writeText("""{"mihon":"v0.21.3","library":${input.number("library")},"queries":[""" + "\n" + rows.joinToString(",\n") + "\n]}\n")
}
