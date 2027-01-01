package miharchy.core

import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.SMangaUpdate
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

abstract class FixtureRelatedBase : HttpSource() {
    override val lang = "en"
    override val supportsLatest = false
    override val baseUrl = "http://127.0.0.1:1"

    override suspend fun getPopularManga(page: Int) = MangasPage(listOf(SManga.create().apply { url = "/m/1"; title = "Seed" }), false)
    override suspend fun getLatestUpdates(page: Int) = getPopularManga(page)
    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList) = getPopularManga(page)
    override suspend fun getMangaUpdate(manga: SManga, chapters: List<SChapter>, needsDetails: Boolean, needsChapters: Boolean) = SMangaUpdate(manga, emptyList())
    override suspend fun getPageList(chapter: SChapter) = emptyList<Page>()
    override fun getMangaUrl(manga: SManga) = baseUrl + manga.url
    override fun getChapterUrl(chapter: SChapter) = baseUrl + chapter.url
}

/** Suggests two titles, plus the manga itself and a repeat, which core drops. */
class FixtureRelated : FixtureRelatedBase() {
    override val name = "Fixture Related"
    override val supportsRelatedMangas = true
    override suspend fun fetchRelatedMangaList(manga: SManga) = listOf(
        SManga.create().apply { url = "/m/2"; title = "Like ${manga.title}" },
        SManga.create().apply { url = manga.url; title = manga.title },
        SManga.create().apply { url = "/m/3"; title = "Also"; thumbnail_url = "$baseUrl/3.png" },
        SManga.create().apply { url = "/m/2"; title = "Like ${manga.title}" },
    )
}

/** Has suggestions it never offers: supportsRelatedMangas is false, so core must not ask. */
class FixtureUnrelated : FixtureRelatedBase() {
    override val name = "Fixture Unrelated"
    override suspend fun fetchRelatedMangaList(manga: SManga): List<SManga> = error("asked a source without related titles")
}

/** Says it has suggestions but left the call a TODO(): core answers unsupported, not a crash. */
class FixtureRelatedTodo : FixtureRelatedBase() {
    override val name = "Fixture Related Todo"
    override val supportsRelatedMangas = true
    override suspend fun fetchRelatedMangaList(manga: SManga): List<SManga> = TODO()
}

class RelatedTest {
    private val work = Files.createTempDirectory("related")

    private fun related(source: Class<*>, pkg: String, check: suspend (Browse, Long) -> Unit) = runBlocking {
        TestRepo(work, pkg).use { repo ->
            val (ks, key) = repo.keystore(pkg.substringAfterLast('.'))
            repo.publish(key, 1, repo.jar(listOf(source), ks))
            Database(work.resolve("$pkg.db")).use { db ->
                val extensions = Extensions(db, TestHost.host, work.resolve("ext-$pkg"), allowPlainHttp = true)
                extensions.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                extensions.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
                val browse = Browse(db, TestHost.host, extensions, work.resolve("covers-$pkg"), DownloadsFolder(work.resolve("downloads-$pkg")))
                val sid = browse.routes.call("source.list")["sources"]!!.jsonArray.last().jsonObject["id"]!!.jsonPrimitive.content
                val id = browse.routes.call("source.popular", buildJsonObject { put("source", sid); put("page", 1) })["mangas"]!!.jsonArray.single().jsonObject["id"]!!.jsonPrimitive.long
                check(browse, id)
            }
        }
    }

    @Test
    fun aSourceWithRelatedTitlesGivesThemAsListedMangaWithoutTheMangaItselfOrRepeats() = related(FixtureRelated::class.java, "eu.kanade.tachiyomi.extension.en.fixturerelated") { browse, id ->
        val reply = browse.routes.call("manga.related", buildJsonObject { put("id", id) })
        assertTrue(reply["supported"]!!.jsonPrimitive.content.toBoolean())
        val mangas = reply["mangas"]!!.jsonArray.map { it.jsonObject }
        assertEquals(listOf("Like Seed", "Also"), mangas.map { it["title"]!!.jsonPrimitive.content })
        // Each one is a stored manga, so the detail view opens it by id.
        val also = mangas[1]
        assertEquals("Also", browse.routes.call("manga.get", buildJsonObject { put("id", also["id"]!!.jsonPrimitive.long) })["manga"]!!.jsonObject["title"]!!.jsonPrimitive.content)
        assertEquals("/api/cover/${also["id"]!!.jsonPrimitive.long}", also["thumbnailUrl"]!!.jsonPrimitive.content)
        assertFalse(also["inLibrary"]!!.jsonPrimitive.content.toBoolean())
    }

    @Test
    fun aSourceWithoutRelatedTitlesAnswersUnsupportedAndIsNeverAsked() = related(FixtureUnrelated::class.java, "eu.kanade.tachiyomi.extension.en.fixtureunrelated") { browse, id ->
        val reply = browse.routes.call("manga.related", buildJsonObject { put("id", id) })
        assertEquals(setOf("supported"), reply.keys)
        assertFalse(reply["supported"]!!.jsonPrimitive.content.toBoolean())
        browse.routes.expect(Kind.notFound, "manga.related", buildJsonObject { put("id", id + 1000) })
    }

    @Test
    fun aSourceThatLeftRelatedTitlesATodoAnswersUnsupported() = related(FixtureRelatedTodo::class.java, "eu.kanade.tachiyomi.extension.en.fixturerelatedtodo") { browse, id ->
        assertFalse(browse.routes.call("manga.related", buildJsonObject { put("id", id) })["supported"]!!.jsonPrimitive.content.toBoolean())
    }
}
