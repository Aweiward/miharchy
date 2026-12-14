package miharchy.sync

import eu.kanade.tachiyomi.data.backup.models.Backup
import eu.kanade.tachiyomi.data.backup.models.BackupHistory
import java.io.ByteArrayOutputStream
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

private const val ASURA = 6247824327199706550L
private const val ATSUMARU = 2327480808438768017L

// Real backups from a phone, 2026-12-14: TachiyomiSY (eu.kanade.tachiyomi.sy) and Komikku (app.komikku), with the same
// two sources, categories, read and bookmarked chapters, and two Overgeared entries (one per source).
class ForkBackupTest {
    private val sy = javaClass.getResource("/tachiyomisy-1.13.2.tachibk")!!.readBytes()
    private val komikku = javaClass.getResource("/komikku-1.14.2.tachibk")!!.readBytes()

    private fun Backup.history(url: String) = backupManga.single { it.url == url }.history.associate { it.url to it }

    @Test fun `a TachiyomiSY backup brings its library, categories, read state, bookmarks and history`() {
        val backup = decodeBackup(sy)
        val library = backup.toLibrary()
        assertEquals(7, library.manga.size)
        assertTrue(library.manga.values.all { it.inLibrary })
        assertEquals(listOf("Manhwa", "Manga", "Manhua", "Random"), library.categories)
        val pastor = library.manga.getValue(MangaKey(ASURA, "/series/the-former-pastor-s-otherworldly-life"))
        assertEquals(setOf("Manga"), pastor.categories)
        assertEquals(ChapterState(read = true, lastPageRead = 24), pastor.chapter("/series/the-former-pastor-s-otherworldly-life/chapter/2"))
        assertEquals(ChapterState(lastPageRead = 1), pastor.chapter("/series/the-former-pastor-s-otherworldly-life/chapter/3"))
        assertEquals(ChapterState(bookmark = true), pastor.chapter("/series/the-former-pastor-s-otherworldly-life/chapter/4"))
        assertEquals(setOf("Manhua"), library.manga.getValue(MangaKey(ASURA, "/series/fell-into-the-murim-with-an-insta-kill-skill")).categories)
        assertEquals(
            BackupHistory("/series/the-former-pastor-s-otherworldly-life/chapter/2", 1797269417259, 28030),
            backup.history("/series/the-former-pastor-s-otherworldly-life")["/series/the-former-pastor-s-otherworldly-life/chapter/2"],
        )
        assertEquals(3, backup.backupManga.single { it.url == "/series/damn-reincarnation" }.history.size)
        assertEquals(listOf("Asura Scans", "Atsumaru"), backup.backupSources.map { it.name })
        // The phone tracked nothing, so the file has no track to bring.
        assertTrue(backup.backupManga.all { it.tracking.isEmpty() })
    }

    @Test fun `a Komikku backup brings its library, categories, read state, bookmarks and history`() {
        val backup = decodeBackup(komikku)
        val library = backup.toLibrary()
        assertEquals(6, library.manga.size)
        assertTrue(library.manga.values.all { it.inLibrary })
        assertEquals(listOf("Manhwa", "Manhua", "Random"), library.categories)
        val murim = library.manga.getValue(MangaKey(ASURA, "/series/fell-into-the-murim-with-an-insta-kill-skill"))
        assertEquals(setOf("Manhwa"), murim.categories)
        assertEquals(ChapterState(read = true, lastPageRead = 29), murim.chapter("/series/fell-into-the-murim-with-an-insta-kill-skill/chapter/2"))
        assertEquals(ChapterState(lastPageRead = 1), murim.chapter("/series/fell-into-the-murim-with-an-insta-kill-skill/chapter/3"))
        assertEquals(ChapterState(bookmark = true), murim.chapter("/series/fell-into-the-murim-with-an-insta-kill-skill/chapter/4"))
        assertEquals(setOf("Random"), library.manga.getValue(MangaKey(ASURA, "/series/the-former-pastor-s-otherworldly-life")).categories)
        assertEquals(
            BackupHistory("/series/reincarnation-of-the-suicidal-battle-god/chapter/3", 1797272660089, 126663),
            backup.history("/series/reincarnation-of-the-suicidal-battle-god")["/series/reincarnation-of-the-suicidal-battle-god/chapter/3"],
        )
        assertEquals(4, backup.backupManga.single { it.url == "/series/reincarnation-of-the-suicidal-battle-god" }.history.size)
        assertTrue(backup.backupManga.all { it.tracking.isEmpty() })
    }

    @Test fun `the fixtures carry fork-only fields, and still decode`() {
        // SY: saved searches (600) at the top, uid and lastModifiedAt (602, 603) on each category.
        assertTrue(600 in fieldNumbers(gunzip(sy)))
        val syCategory = lengthDelimited(gunzip(sy)).first { it.first == 2 }.second
        assertTrue(fieldNumbers(syCategory).containsAll(listOf(602, 603)))
        // Both: the abandoned sync attempt's lastModifiedAt and version (106, 109) on each manga, which Mihon dropped.
        for (file in listOf(sy, komikku)) {
            val manga = lengthDelimited(gunzip(file)).filter { it.first == 1 }
            assertTrue(manga.all { fieldNumbers(it.second).containsAll(listOf(106, 109)) })
            assertEquals(manga.size, decodeBackup(file).backupManga.size)
        }
        assertEquals(4, decodeBackup(sy).backupCategories.size)
    }

    @Test fun `fork-only fields the fixtures lack are skipped too`() {
        val syManga = message(
            1,
            varint(1, 99) + string(2, "/merged") + string(3, "Merged") +
                message(600, string(1, "/child")) + message(601, string(1, "meta")) + varint(602, 2) + string(603, "https://cover") +
                message(604, varint(1, 1)) + string(800, "Title") + string(801, "Artist") + string(802, "Author") + string(804, "Description") +
                string(805, "Action") + string(805, "Drama"),
        )
        val syTop = message(601, string(1, "feed")) + message(602, string(1, "source category")) + message(11000, string(1, "x")) + message(11001, string(1, "x"))
        val fromSy = decodeBackup(gzip(gunzip(sy) + syManga + syTop)).toLibrary()
        assertEquals(MangaState("Merged", inLibrary = true, categories = emptySet(), chapters = emptyMap()), fromSy.manga[MangaKey(99, "/merged")])
        assertEquals(8, fromSy.manga.size)

        // Komikku: feeds (610) at the top, and a hidden category (900).
        val hidden = message(2, string(1, "Hidden") + varint(2, 9) + varint(900, 1))
        val fromKomikku = decodeBackup(gzip(gunzip(komikku) + message(600, string(1, "search")) + message(610, string(1, "feed")) + hidden)).toLibrary()
        assertEquals(listOf("Manhwa", "Manhua", "Random", "Hidden"), fromKomikku.categories)
    }

    @Test fun `today the two Overgeared entries and SY's Manga category arrive as plain ones`() {
        // Neither file holds a merged entry (SY 600) or a hidden flag (Komikku 900): each Overgeared is its own entry.
        val library = decodeBackup(sy).toLibrary()
        for (key in listOf(MangaKey(ASURA, "/series/overgeared"), MangaKey(ATSUMARU, "lC7jY"))) {
            val m = library.manga.getValue(key)
            assertEquals("Overgeared", m.title)
            assertTrue(m.inLibrary)
            assertEquals(emptySet(), m.categories)
        }
        assertTrue("Manga" in library.categories)
    }
}

private fun gunzip(bytes: ByteArray) = GZIPInputStream(bytes.inputStream()).readBytes()

private fun gzip(bytes: ByteArray) = ByteArrayOutputStream().also { out -> GZIPOutputStream(out).use { it.write(bytes) } }.toByteArray()

private fun encodeVarint(value: Long): ByteArray {
    val out = ByteArrayOutputStream()
    var v = value
    while (v and 0x7F.inv().toLong() != 0L) {
        out.write(((v and 0x7F) or 0x80).toInt())
        v = v ushr 7
    }
    out.write(v.toInt())
    return out.toByteArray()
}

private fun varint(field: Int, value: Long) = encodeVarint(field.toLong() shl 3) + encodeVarint(value)

private fun message(field: Int, body: ByteArray) = encodeVarint((field.toLong() shl 3) or 2) + encodeVarint(body.size.toLong()) + body

private fun string(field: Int, value: String) = message(field, value.encodeToByteArray())

/** Every top-level field of a protobuf message, as (number, wire type, raw length-delimited body or null). */
private fun fields(bytes: ByteArray): List<Triple<Int, Int, ByteArray?>> {
    val out = mutableListOf<Triple<Int, Int, ByteArray?>>()
    var i = 0
    fun readVarint(): Long {
        var result = 0L
        var shift = 0
        while (true) {
            val b = bytes[i++].toInt() and 0xFF
            result = result or ((b and 0x7F).toLong() shl shift)
            if (b < 0x80) return result
            shift += 7
        }
    }
    while (i < bytes.size) {
        val key = readVarint()
        val number = (key ushr 3).toInt()
        when (val wire = (key and 7).toInt()) {
            0 -> { readVarint(); out += Triple(number, wire, null) }
            1 -> { i += 8; out += Triple(number, wire, null) }
            5 -> { i += 4; out += Triple(number, wire, null) }
            2 -> { val n = readVarint().toInt(); out += Triple(number, wire, bytes.copyOfRange(i, i + n)); i += n }
            else -> error("wire type $wire")
        }
    }
    return out
}

private fun fieldNumbers(bytes: ByteArray) = fields(bytes).map { it.first }.toSet()

private fun lengthDelimited(bytes: ByteArray) = fields(bytes).mapNotNull { (n, _, body) -> body?.let { n to it } }
