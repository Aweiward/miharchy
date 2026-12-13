package miharchy.core

import eu.kanade.tachiyomi.network.GET
import eu.kanade.tachiyomi.network.HostCookieJar
import eu.kanade.tachiyomi.network.UserAgentOverrides
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import okhttp3.HttpUrl.Companion.toHttpUrl
import kotlinx.serialization.json.jsonArray
import okhttp3.OkHttpClient
import java.io.File
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.test.fail

/** source.setCookies (#98): what miharchy-webview brings back reaches the host's cookie jar and user agent overrides. */
class WebViewLoginTest {
    private val work = Files.createTempDirectory("webview")

    private fun cookie(name: String, value: String, domain: String, expires: Long? = null, httpOnly: Boolean = false) = buildJsonObject {
        put("name", name); put("value", value); put("domain", domain); put("path", "/")
        if (expires == null) put("expires", JsonNull) else put("expires", expires)
        put("secure", false); put("httpOnly", httpOnly)
    }

    @Test fun `the login's cookies and user agent go with the site's requests`() = runBlocking {
        val seen = mutableListOf<Pair<String?, String?>>()
        // localhost, not 127.0.0.1: the host is shared by every test, and the override stays for its host.
        Site { ex -> synchronized(seen) { seen += ex.requestHeaders.getFirst("Cookie") to ex.requestHeaders.getFirst("User-Agent") }; "ok".toByteArray() }.use { site ->
            val url = site.url.replace("127.0.0.1", "localhost")
            Database(work.resolve("core.db")).use { db ->
                val browse = Browse(db, TestHost.host, Extensions(db, TestHost.host, work.resolve("extensions")), work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                val ua = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"
                val reply = browse.routes.call("source.setCookies", buildJsonObject {
                    put("source", "1"); put("url", "$url/"); put("userAgent", ua)
                    putJsonArray("cookies") {
                        add(cookie("login", "abc", "localhost", expires = System.currentTimeMillis() + 3_600_000, httpOnly = true))
                        add(cookie("sess", "1", "localhost"))
                        add(cookie("ad", "x", ".tracker.example"))
                    }
                })
                assertEquals(2, reply["stored"]!!.jsonPrimitive.int, "the third party's cookie stays out")

                // The host sends both for this core run.
                val held = TestHost.host.call(buildJsonObject { put("op", "cookies"); put("url", "$url/list") })
                assertEquals(setOf("login=abc", "sess=1"), held.jsonArray.map { it.jsonPrimitive.content }.toSet())
                // After a restart: the host's files (cookies.txt, useragents.txt) give the login cookie, not the session one,
                // and the override user agent.
                val files = File(TestHost.dir, "files")
                val overrides = UserAgentOverrides(File(files, "useragents.txt"))
                assertEquals(ua, overrides.forHost("localhost"))
                val restarted = OkHttpClient.Builder().cookieJar(HostCookieJar(File(files, "cookies.txt"))).addNetworkInterceptor(overrides).build()
                restarted.newCall(GET("$url/list")).execute().use { assertEquals(200, it.code) }
                val (sent, agent) = synchronized(seen) { seen.last() }
                assertEquals("login=abc", sent)
                assertEquals(ua, agent, "UserAgentOverrides puts the login's user agent on the site's requests")

                for (bad in listOf(
                    buildJsonObject { put("source", "1"); put("url", "ftp://x/"); put("userAgent", ua); putJsonArray("cookies") {} },
                    buildJsonObject { put("source", "1"); put("url", "$url/"); put("userAgent", ""); putJsonArray("cookies") {} },
                    buildJsonObject { put("source", "1"); put("url", "$url/"); put("userAgent", ua) },
                )) {
                    try { browse.routes.call("source.setCookies", bad); fail("refused: $bad") } catch (e: ApiError) { assertEquals(Kind.invalid, e.kind) }
                }
            }
        }
    }

    @Test fun `a login that went through a subdomain keeps each cookie on its own domain`() {
        val now = System.currentTimeMillis()
        val list = listOf(
            buildJsonObject { put("name", "cf_clearance"); put("value", "1"); put("domain", ".example.com"); put("expires", now + 60_000) },
            buildJsonObject { put("name", "auth"); put("value", "2"); put("domain", "auth.example.com") },
            buildJsonObject { put("name", "ad"); put("value", "3"); put("domain", ".google.com") },
            buildJsonObject { put("name", "lookalike"); put("value", "4"); put("domain", "notexample.com") },
            buildJsonObject { put("name", "bad value"); put("value", " 5"); put("domain", "example.com") },
        )
        val got = webCookies("https://www.example.com/".toHttpUrl(), list)
        assertEquals(listOf("https://example.com/", "https://auth.example.com/"), got.map { it.first })
        // Each parses on its own URL as the host's setCookies does it, and reaches www.example.com only if it should.
        val parsed = got.map { (u, raw) -> okhttp3.Cookie.parse(u.toHttpUrl(), raw) ?: fail("unparsable: $raw") }
        assertTrue(parsed[0].matches("https://www.example.com/".toHttpUrl()), "a domain cookie reaches every subdomain")
        assertTrue(parsed[0].persistent)
        assertTrue(!parsed[1].matches("https://www.example.com/".toHttpUrl()) && parsed[1].matches("https://auth.example.com/x".toHttpUrl()), "a host-only cookie stays on its host")
        assertTrue(!parsed[1].persistent, "no expiry: a session cookie")
        // An IPv6 site's URL keeps its brackets, so the host can parse it.
        val v6 = webCookies("http://[::1]:8080/".toHttpUrl(), listOf(buildJsonObject { put("name", "a"); put("value", "1"); put("domain", "::1") }))
        assertEquals(listOf("https://[::1]/"), v6.map { it.first })
    }
}
