package miharchy.core

import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.SMangaUpdate
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpsConfigurator
import com.sun.net.httpserver.HttpsServer
import java.net.InetSocketAddress
import java.nio.file.Files
import java.nio.file.Path
import java.security.KeyStore
import java.util.concurrent.atomic.AtomicInteger
import javax.net.ssl.KeyManagerFactory
import javax.net.ssl.SSLContext
import javax.net.ssl.TrustManagerFactory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Two sources a test jar carries. They load from the test class path, so these tests prove the checks, not where classes come from. */
abstract class Fixture(override val id: Long) : Source {
    override val name = "Fixture $id"
    override val supportsLatest = false
    override suspend fun getPopularManga(page: Int) = MangasPage(emptyList(), false)
    override suspend fun getLatestUpdates(page: Int) = MangasPage(emptyList(), false)
    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList) = MangasPage(emptyList(), false)
    override suspend fun getMangaUpdate(manga: SManga, chapters: List<SChapter>, needsDetails: Boolean, needsChapters: Boolean): SMangaUpdate = error("unused")
    override suspend fun getPageList(chapter: SChapter): List<Page> = emptyList()
}
class FixtureA : Fixture(4242)
class FixtureB : Fixture(4343)

class ExtensionsTest {
    private val work = Files.createTempDirectory("ext")
    private val pkg = "eu.kanade.tachiyomi.extension.en.fixture"
    private val repo = TestRepo(work, pkg)
    private val base = repo.base
    private fun keystore(name: String) = repo.keystore(name)
    private fun jar(classes: List<Class<*>>, ks: Path?) = repo.jar(classes, ks)
    private fun publish(key: String, code: Int, jar: ByteArray?) = repo.publish(key, code, jar)

    private suspend fun dueMeta(db: Database): String? =
        db.run { c -> c.query("SELECT value FROM metas WHERE scope = 'global' AND owner = 0 AND key = ?", UPDATES_DUE) { it.getString(1) }.firstOrNull() }

    private fun extensions(db: Database) = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
    private suspend fun Extensions.call(route: String, body: JsonObject = JsonObject(emptyMap())) = routes.call(route, body)
    private suspend fun Extensions.expect(kind: Kind, route: String, body: JsonObject) = routes.expect(kind, route, body)
    private suspend fun loaded(id: Long) = runCatching { TestHost.host.handle(buildJsonObject { put("op", "popular"); put("source", id.toString()) }) }.isSuccess
    private fun url(u: String) = buildJsonObject { put("url", u) }
    private val install = buildJsonObject { put("pkgName", pkg) }

    @Test
    fun anyRepoAddressFormAddsAndRemovesTheSameRepo() = runBlocking {
        val (_, key) = keystore("a")
        publish(key, 1, jar(listOf(FixtureA::class.java), null))
        Database(work.resolve("core.db")).use { db ->
            val ext = extensions(db)
            val repo = ext.call("extensionRepo.add", url("$base/index.min.json"))["repo"]!!.jsonObject
            assertEquals("$base/index.json", repo["indexUrl"]!!.jsonPrimitive.content)
            assertEquals("Fixture repo", repo["name"]!!.jsonPrimitive.content)
            ext.call("extensionRepo.add", url("$base/"))
            assertEquals(1, ext.call("extensionRepo.list")["repos"]!!.jsonArray.size)
            ext.call("extensionRepo.remove", url(repo["indexUrl"]!!.jsonPrimitive.content))
            assertEquals(0, ext.call("extensionRepo.list")["repos"]!!.jsonArray.size)
            ext.expect(Kind.invalid, "extensionRepo.add", url("ftp://example.org"))
            ext.expect(Kind.invalid, "extensionRepo.add", url("${base.removeSuffix("/repo")}/nothing"))
        }
    }

    @Test
    fun aRepoWithoutJarsOrWhoseKeyChangedIsRefused() = runBlocking {
        val (_, key) = keystore("b")
        Database(work.resolve("core.db")).use { db ->
            val ext = extensions(db)
            publish(key, 1, null)
            ext.expect(Kind.invalid, "extensionRepo.add", url(base))
            publish(key, 1, jar(listOf(FixtureA::class.java), null))
            ext.call("extensionRepo.add", url(base))
            publish("0".repeat(64), 1, jar(listOf(FixtureA::class.java), null))
            ext.expect(Kind.invalid, "extensionRepo.add", url(base))
            assertEquals(1, ext.call("extension.list")["errors"]!!.jsonArray.size)
            // cached answers from the index already held, with no fetch, so the broken repo shows no error (#394).
            val cached = ext.call("extension.list", buildJsonObject { put("cached", true) })
            assertEquals(0, cached["errors"]!!.jsonArray.size)
            assertEquals(1, cached["extensions"]!!.jsonArray.size)
        }
    }

    // One ordered story, because a JVM has one host and its source ids are shared.
    @Test
    fun aJarLoadsOnlyWithItsPinnedKeyAndUpdatesAndRemovesCleanly() = runBlocking {
        val (good, key) = keystore("good")
        val (other, _) = keystore("other")
        val dir = work.resolve("extensions")
        Database(work.resolve("core.db")).use { db ->
            val ext = extensions(db)
            publish(key, 1, jar(listOf(FixtureA::class.java, FixtureB::class.java), other))
            ext.call("extensionRepo.add", url(base))
            ext.expect(Kind.invalid, "extension.install", install)
            publish(key, 1, jar(listOf(FixtureA::class.java, FixtureB::class.java), null))
            ext.expect(Kind.invalid, "extension.install", install)
            assertFalse(loaded(4242))
            assertEquals(listOf(), Files.list(dir).use { s -> s.map { it.fileName.toString() }.toList() })

            publish(key, 1, jar(listOf(FixtureA::class.java, FixtureB::class.java), good))
            val installed = ext.call("extension.install", install)["extension"]!!.jsonObject
            assertEquals("true", installed["isInstalled"].toString())
            assertEquals("\"NSFW\"", installed["contentWarning"].toString())
            assertEquals("\"Fixture\"", installed["name"].toString())
            assertEquals(listOf("4242", "4343"), installed["sources"]!!.jsonArray.map { it.jsonObject["id"]!!.jsonPrimitive.content })
            assertTrue(loaded(4242) && loaded(4343))

            publish(key, 2, jar(listOf(FixtureA::class.java), good))
            val row = ext.call("extension.list")["extensions"]!!.jsonArray.single().jsonObject
            assertEquals("true", row["hasUpdate"].toString())
            // The bar mark notifies from this meta (#452); refresh() is the daily read of the repos.
            ext.refresh()
            assertEquals("""[{"pkgName":"$pkg","name":"Fixture","version":2}]""", dueMeta(db))
            ext.call("extension.updateAll", buildJsonObject {})
            assertTrue(loaded(4242))
            assertFalse(loaded(4343), "the update dropped this source")
            assertEquals(setOf("$pkg-2.jar", "$pkg.json"), Files.list(dir).use { s -> s.map { it.fileName.toString() }.toList() }.toSet())
            ext.call("extension.list", buildJsonObject { put("cached", true) })
            assertEquals("[]", dueMeta(db), "an installed update leaves the meta")
        }
        // A restart loads what is installed, with the key pinned at install.
        Database(work.resolve("core.db")).use { db ->
            TestHost.host.handle(buildJsonObject { put("op", "unload"); put("sources", kotlinx.serialization.json.JsonArray(listOf(kotlinx.serialization.json.JsonPrimitive("4242")))) })
            val ext = extensions(db)
            ext.start()
            assertTrue(loaded(4242))
            ext.call("extension.list")
            // With its repo gone, no repo offers it: the reply is null, and the view drops the row.
            ext.call("extensionRepo.remove", url(base))
            assertEquals("true", ext.call("extension.list")["extensions"]!!.jsonArray.single().jsonObject["isObsolete"].toString())
            assertEquals(kotlinx.serialization.json.JsonNull, ext.call("extension.remove", install)["extension"])
            assertFalse(loaded(4242))
            assertEquals(listOf(), Files.list(dir).use { s -> s.map { it.fileName.toString() }.toList() })
        }
        repo.close()
    }

    @Test
    fun startLoadsAnInstalledJarOnlyWhenItsRepoIsHttps() = runBlocking<Unit> {
        val (good, key) = keystore("startgate")
        val dir = work.resolve("gate")
        val metaFile = dir.resolve("$pkg.json")
        val unload = buildJsonObject { put("op", "unload"); put("sources", kotlinx.serialization.json.JsonArray(listOf(kotlinx.serialization.json.JsonPrimitive("4242")))) }
        publish(key, 1, jar(listOf(FixtureA::class.java), good))
        Database(work.resolve("gate.db")).use { db ->
            // Installed from a plain http repo (test-only allowPlainHttp), as an older version allowed.
            val legacy = Extensions(db, TestHost.host, dir, allowPlainHttp = true)
            legacy.call("extensionRepo.add", url(base))
            legacy.call("extension.install", install)
            assertTrue(loaded(4242))
            TestHost.host.handle(unload)
            assertFalse(loaded(4242))

            // Production rules: the legacy http entry is not loaded, so its saved key is not used.
            val strict = Extensions(db, TestHost.host, dir)
            strict.start()
            assertFalse(loaded(4242), "a jar from a plain http repo must not load")
            // It can still be removed cleanly, and so can its repo.
            strict.call("extension.remove", install)
            assertFalse(Files.exists(metaFile))
            strict.call("extensionRepo.remove", url(base))
            assertEquals(listOf(), Files.list(dir).use { s -> s.map { it.fileName.toString() }.toList() })

            // The same jar with an https repo saved loads at startup.
            legacy.call("extensionRepo.add", url(base))
            legacy.call("extension.install", install)
            TestHost.host.handle(unload)
            Files.writeString(metaFile, Files.readString(metaFile).replace(base, "https://repo.example"))
            Extensions(db, TestHost.host, dir).start()
            assertTrue(loaded(4242), "a jar from an https repo loads")
            Extensions(db, TestHost.host, dir).call("extension.remove", install)
        }
    }

    /** A local https:// server with a throwaway self-signed certificate, and the [SSLContext] that trusts it. */
    private inner class Tls(val handle: (HttpExchange) -> Unit) : AutoCloseable {
        private val ks = work.resolve("tls-${System.nanoTime()}.p12")
        val ssl: SSLContext
        private val server: HttpsServer
        val url: String

        init {
            val keytool = Path.of(System.getProperty("java.home"), "bin", "keytool").toString()
            val p = ProcessBuilder(keytool, "-genkeypair", "-keystore", ks.toString(), "-storetype", "PKCS12", "-storepass", "secret", "-alias", "k",
                "-keyalg", "RSA", "-keysize", "2048", "-dname", "CN=localhost", "-ext", "san=ip:127.0.0.1", "-validity", "30").redirectErrorStream(true).start()
            val out = p.inputStream.readAllBytes().toString(Charsets.UTF_8)
            check(p.waitFor() == 0) { "keytool failed: $out" }
            val store = KeyStore.getInstance("PKCS12").apply { Files.newInputStream(ks).use { load(it, "secret".toCharArray()) } }
            val server = SSLContext.getInstance("TLS").apply {
                init(KeyManagerFactory.getInstance("SunX509").apply { init(store, "secret".toCharArray()) }.keyManagers, null, null)
            }
            ssl = SSLContext.getInstance("TLS").apply {
                init(null, TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).apply { init(store) }.trustManagers, null)
            }
            this.server = HttpsServer.create(InetSocketAddress("127.0.0.1", 0), 0).apply {
                httpsConfigurator = HttpsConfigurator(server)
                createContext("/") { ex -> handle(ex); ex.close() }
                start()
            }
            url = "https://127.0.0.1:${this.server.address.port}"
        }

        override fun close() = server.stop(0)
    }

    private fun HttpExchange.reply(body: String) {
        val bytes = body.toByteArray()
        sendResponseHeaders(200, bytes.size.toLong()); responseBody.write(bytes)
    }

    private fun HttpExchange.redirect(to: String) {
        responseHeaders.add("Location", to); sendResponseHeaders(302, -1)
    }

    private fun indexJson(jarUrl: String) = """{"name":"Fixture repo","signingKey":"${"a".repeat(64)}","extensionList":{"extensions":[
        {"name":"Tachiyomi: Fixture","packageName":"$pkg","versionCode":"1","versionName":"1.6.1","resources":{"jarUrl":"$jarUrl"}}]}}"""

    @Test
    fun aPlainHttpRepoIsRefusedBeforeAnyRequestAndAStoredOneNeverFetches() = runBlocking {
        val (_, key) = keystore("plain")
        publish(key, 1, jar(listOf(FixtureA::class.java), null))
        var hits = AtomicInteger()
        Site { hits.incrementAndGet(); repo.files[it.requestURI.path] }.use { site ->
            Database(work.resolve("plain.db")).use { db ->
                val strict = Extensions(db, TestHost.host, work.resolve("strict"))
                val e = runCatching { strict.call("extensionRepo.add", url("${site.url}/repo")) }.exceptionOrNull() as ApiError
                assertEquals(Kind.invalid, e.kind)
                assertTrue("HTTPS is required" in e.message!!, e.message)
                assertEquals(0, hits.get(), "no request left for a plain http repo")
                // A repo stored before the rule is kept, listed with an error, and never fetched.
                Extensions(db, TestHost.host, work.resolve("legacy"), allowPlainHttp = true).call("extensionRepo.add", url("${site.url}/repo"))
                val before = hits.get()
                val listed = strict.call("extension.list")
                assertEquals(1, listed["errors"]!!.jsonArray.size)
                assertEquals(before, hits.get(), "a stored http repo is not fetched")
                // It can still be removed.
                strict.call("extensionRepo.remove", url("${site.url}/repo"))
                assertEquals(0, strict.call("extensionRepo.list")["repos"]!!.jsonArray.size)
            }
        }
    }

    @Test
    fun anHttpsRepoWorksButNeitherItsJarNorARedirectMayDropToHttp() = runBlocking {
        val plainHits = AtomicInteger()
        Site { plainHits.incrementAndGet(); indexJson("http://plain.invalid/x.jar").toByteArray() }.use { plain ->
            lateinit var tlsUrl: String
            Tls { ex ->
                when (ex.requestURI.path) {
                    "/ok/index.json" -> ex.reply(indexJson("$tlsUrl/ok/x.jar"))
                    "/hop/index.json" -> ex.redirect("$tlsUrl/ok/index.json")
                    "/down/index.json" -> ex.redirect("${plain.url}/down/index.json")
                    "/plainjar/index.json" -> ex.reply(indexJson("${plain.url}/x.jar"))
                    "/jarredirect/index.json" -> ex.reply(indexJson("$tlsUrl/jarredirect/x.jar"))
                    "/jarredirect/x.jar" -> ex.redirect("${plain.url}/x.jar")
                    else -> ex.sendResponseHeaders(404, -1)
                }
            }.use { tls ->
                tlsUrl = tls.url
                Database(work.resolve("tls.db")).use { db ->
                    val ext = Extensions(db, TestHost.host, work.resolve("tls"), tls = tls.ssl)
                    // Valid https, and an https to https redirect, work as before.
                    assertEquals("${tls.url}/ok/index.json", ext.call("extensionRepo.add", url("${tls.url}/ok"))["repo"]!!.jsonObject["indexUrl"]!!.jsonPrimitive.content)
                    ext.call("extensionRepo.add", url("${tls.url}/hop"))
                    assertEquals(2, ext.call("extensionRepo.list")["repos"]!!.jsonArray.size)
                    // An https repo cannot send its index, and so its signing key, over plain http.
                    val down = runCatching { ext.call("extensionRepo.add", url("${tls.url}/down")) }.exceptionOrNull() as ApiError
                    assertEquals(Kind.invalid, down.kind)
                    assertTrue("HTTPS is required" in down.message!!, down.message)
                    // Nor can its jar be an http address, or redirect to one.
                    for (name in listOf("plainjar", "jarredirect")) Database(work.resolve("$name.db")).use { jdb ->
                        val jext = Extensions(jdb, TestHost.host, work.resolve(name), tls = tls.ssl)
                        jext.call("extensionRepo.add", url("${tls.url}/$name"))
                        val refused = runCatching { jext.call("extension.install", install) }.exceptionOrNull() as ApiError
                        assertEquals(Kind.invalid, refused.kind, refused.message)
                        assertTrue("HTTPS is required" in refused.message!!, refused.message)
                    }
                    assertEquals(0, plainHits.get(), "no request reached the plain http server")
                }
            }
        }
    }
}
