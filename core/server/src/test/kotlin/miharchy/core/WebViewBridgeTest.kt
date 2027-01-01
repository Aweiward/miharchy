package miharchy.core

import android.app.Dialog
import android.os.Handler
import android.os.Looper
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import eu.kanade.tachiyomi.network.GET
import eu.kanade.tachiyomi.network.NetworkHelper
import eu.kanade.tachiyomi.network.awaitSuccess
import eu.kanade.tachiyomi.source.model.FilterList
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.model.Page
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.SMangaUpdate
import eu.kanade.tachiyomi.source.online.HttpSource
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsText
import io.ktor.http.HttpHeaders
import io.ktor.server.testing.testApplication
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.supervisorScope
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import org.chromium.support_lib_glue.SupportLibReflectionUtil
import org.junit.jupiter.api.Assumptions
import yomi.host.Protocol
import yomi.host.WebViewCallContext
import yomi.host.WebViewCallState
import yomi.host.WebViewContextElement
import yomi.host.WebViewUnavailableException
import yomi.host.WebViews
import java.lang.reflect.InvocationHandler
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.attribute.PosixFilePermissions
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail

/** Shared knobs for [WebViewFixtureSource], registered through [TestRepo] to exercise real Updates, Downloads, and Browse routes. */
object WebViewFixture {
    @Volatile var base = ""
    @Volatile var updateMode = "normal"   // "normal" | "okhttp-present" | "leak"
    @Volatile var pagesMode = "normal"    // "normal" | "turnstile-handler" | "present"
    @Volatile var imageMode = "normal"    // "normal" | "bg-verify-gated"
    @Volatile var bgImageEntered = CountDownLatch(1)
    @Volatile var bgImageRelease = CountDownLatch(1)
    @Volatile var turnstileRelease = CountDownLatch(1)
    val imageCalls = AtomicInteger(0)
}

class WebViewFixtureSource : HttpSource() {
    override val name = "WebView Fixture"
    override val lang = "en"
    override val supportsLatest = false
    override val baseUrl get() = WebViewFixture.base

    // Uses network.client.newBuilder() just like real Keiyoushi extensions (e.g. MangaFire VrfSigner).
    override val client: OkHttpClient = network.client.newBuilder()
        .addInterceptor { chain ->
            if (WebViewFixture.updateMode == "okhttp-present" && chain.request().url.encodedPath == "/trigger-okhttp") {
                val cancelled = CountDownLatch(1)
                Handler(Looper.getMainLooper()).post {
                    val wv = WebView(null)
                    val d = Dialog(null).apply {
                        setContentView(wv)
                        setOnCancelListener {
                            wv.destroy()
                            cancelled.countDown()
                        }
                    }
                    d.show()
                }
                if (cancelled.await(5, TimeUnit.SECONDS)) throw java.io.IOException("Captcha cancelled")
                throw java.io.IOException("Timed out waiting for dialog cancel")
            }
            if (WebViewFixture.imageMode == "bg-verify-gated" && chain.request().url.encodedPath == "/page0.png") {
                WebViewFixture.imageCalls.incrementAndGet()
                if (!WebViewCallContext.isInteractive()) {
                    WebViewFixture.bgImageEntered.countDown()
                    WebViewFixture.bgImageRelease.await(5, TimeUnit.SECONDS)
                    val cancelled = CountDownLatch(1)
                    Handler(Looper.getMainLooper()).post {
                        val wv = WebView(null)
                        val d = Dialog(null).apply {
                            setContentView(wv)
                            setOnCancelListener {
                                wv.destroy()
                                cancelled.countDown()
                            }
                        }
                        d.show()
                    }
                    if (cancelled.await(5, TimeUnit.SECONDS)) throw java.io.IOException("Captcha cancelled")
                    throw java.io.IOException("Timed out waiting for dialog cancel")
                }
            }
            chain.proceed(chain.request())
        }.build()

    private fun manga() = SManga.create().apply { url = "/m/1"; title = "WV Test Manga"; thumbnail_url = "$baseUrl/cover.png" }

    override suspend fun getPopularManga(page: Int) = MangasPage(listOf(manga()), false)
    override suspend fun getLatestUpdates(page: Int) = MangasPage(emptyList(), false)
    override suspend fun getSearchManga(page: Int, query: String, filters: FilterList) = MangasPage(listOf(manga()), false)
    override fun getMangaUrl(manga: SManga) = baseUrl + manga.url
    override fun getChapterUrl(chapter: SChapter) = baseUrl + chapter.url

    override suspend fun getMangaUpdate(manga: SManga, chapters: List<SChapter>, needsDetails: Boolean, needsChapters: Boolean): SMangaUpdate {
        when (WebViewFixture.updateMode) {
            "okhttp-present" -> {
                // Uses Call.awaitSuccess() (OkHttp enqueue -> worker thread) just like real extensions!
                client.newCall(GET("$baseUrl/trigger-okhttp")).awaitSuccess().close()
            }
            "leak" -> {
                // Intentionally creates a WebView and never calls destroy().
                val created = CountDownLatch(1)
                Handler(Looper.getMainLooper()).post {
                    val wv = WebView(null)
                    wv.loadDataWithBaseURL("https://example.test/", "<p>leaked</p>", "text/html", "UTF-8", null)
                    created.countDown()
                }
                created.await(5, TimeUnit.SECONDS)
            }
        }
        val details = manga().apply { initialized = true }
        val ch = SChapter.create().apply { url = "/c/1"; name = "Chapter 1"; chapter_number = 1f; date_upload = 1_700_000_000_000 }
        return SMangaUpdate(details, listOf(ch))
    }

    override suspend fun getPageList(chapter: SChapter): List<Page> {
        when (WebViewFixture.pagesMode) {
            "turnstile-handler" -> {
                // Mirrors extensions that load Turnstile inside Handler.post and block on a long latch.
                val latch = WebViewFixture.turnstileRelease
                Handler(Looper.getMainLooper()).post {
                    val wv = WebView(null)
                    wv.loadDataWithBaseURL(
                        "https://example.test/",
                        "<script src=\"https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit\"></script>",
                        "text/html",
                        "UTF-8",
                        null,
                    )
                }
                latch.await(10, TimeUnit.SECONDS)
                throw java.io.IOException("Turnstile latch timed out")
            }
            "present" -> {
                val cancelled = CountDownLatch(1)
                Handler(Looper.getMainLooper()).post {
                    val wv = WebView(null)
                    val d = Dialog(null).apply {
                        setContentView(wv)
                        setOnCancelListener {
                            wv.destroy()
                            cancelled.countDown()
                        }
                    }
                    d.show()
                }
                if (cancelled.await(5, TimeUnit.SECONDS)) throw java.io.IOException("Captcha cancelled")
                throw java.io.IOException("Present timed out")
            }
        }
        return listOf(Page(0, "", "$baseUrl/page0.png"))
    }
}

/**
 * Integration tests spawning the real `miharchy-webview --bridge` binary against local [Site] fixtures.
 * Uses the worktree's fresh build (never `~/.local/share/miharchy/native/miharchy-webview`).
 * Fails in CI if the binary is missing; skips cleanly with a printed reason on developer machines without Qt WebEngine.
 */
class WebViewBridgeTest {
    init {
        // Ensure Injekt + NetworkHelper + HostCookieJar are initialized once, as in core.
        TestHost.host
    }

    private fun findBinary(): Path? {
        val env = System.getenv("MIHARCHY_WEBVIEW_BIN")?.takeIf { it.isNotBlank() }
        if (env != null) return Path.of(env).takeIf { Files.isRegularFile(it) && Files.isExecutable(it) }
        val prop = System.getProperty("miharchy.webview.bin")?.takeIf { it.isNotBlank() }
        if (prop != null) return Path.of(prop).takeIf { Files.isRegularFile(it) && Files.isExecutable(it) }
        return null
    }

    private fun requireBinary(): Path {
        val bin = findBinary()
        if (bin == null) {
            val reason = "WebViewBridgeTest skipped: worktree miharchy-webview binary not built (set MIHARCHY_WEBVIEW_BIN or install cmake + qt6-webengine + qt6-webchannel)"
            if (System.getenv("CI") == "true") fail("CI requires miharchy-webview to be built: $reason")
            System.err.println(reason)
            Assumptions.assumeTrue(false, reason)
        }
        return bin!!
    }

    private fun <T> onMain(block: () -> T): T {
        val out = CompletableFuture<T>()
        Handler(Looper.getMainLooper()).post {
            try {
                out.complete(block())
            } catch (e: Throwable) {
                out.completeExceptionally(e)
            }
        }
        return out.get(15, TimeUnit.SECONDS)
    }

    private fun evalSync(wv: WebView, script: String, timeoutSec: Long = 10): String {
        val res = CompletableFuture<String>()
        onMain { wv.evaluateJavascript(script) { res.complete(it) } }
        return res.get(timeoutSec, TimeUnit.SECONDS)
    }

    private fun <T> withBridge(
        maxViews: Int = 2,
        idleTimeoutMs: Long = 60_000L,
        allowPresent: Boolean = false,
        profileDir: Path? = null,
        block: (WebViewBridge) -> T,
    ): T {
        val bin = requireBinary()
        val ownedProfile = profileDir == null
        val profile = profileDir ?: Files.createTempDirectory("wv-bridge-test")
        val bridge = WebViewBridge(
            binary = bin,
            profileDir = profile,
            platform = "offscreen",
            allowPresent = allowPresent,
            maxViews = maxViews,
            idleTimeoutMs = idleTimeoutMs,
            seedCookies = ::jarSeedCookies,
        )
        Protocol.bridge = bridge::send
        return try {
            block(bridge)
        } finally {
            Protocol.bridge = null
            bridge.shutdown()
            if (ownedProfile) profile.toFile().deleteRecursively()
        }
    }

    private interface FakeFactory {
        fun createWebView(view: WebView): InvocationHandler
    }

    private interface FakeProvider {
        fun addWebMessageListener(name: String, rules: Array<String>, listener: InvocationHandler)
    }

    private interface FakeMessage {
        fun getData(): String
    }

    private fun addListener(wv: WebView, name: String, origins: Array<String>, onMessage: (String, String) -> Unit) {
        val factory = SupportLibReflectionUtil.createWebViewProviderFactory()
        val createMethod = FakeFactory::class.java.getMethod("createWebView", WebView::class.java)
        val provider = factory.invoke(null, createMethod, arrayOf<Any>(wv)) as InvocationHandler
        val addMethod = FakeProvider::class.java.getMethod("addWebMessageListener", String::class.java, Array<String>::class.java, InvocationHandler::class.java)
        val getDataMethod = FakeMessage::class.java.getMethod("getData")
        val listener = InvocationHandler { _, m, args ->
            if (m.name == "onPostMessage") {
                val msgHandler = args[1] as InvocationHandler
                val data = msgHandler.invoke(null, getDataMethod, null)?.toString().orEmpty()
                val origin = args[2].toString()
                onMessage(data, origin)
            }
            null
        }
        provider.invoke(null, addMethod, arrayOf<Any>(name, origins, listener))
    }

    private fun hostCookiesFor(url: String): Set<String> = runBlocking {
        TestHost.host.call(buildJsonObject {
            put("op", "cookies"); put("url", url)
        }).jsonArray.map { it.jsonPrimitive.content }.toSet()
    }

    private fun setHostCookies(site: String, list: List<Pair<String, String>>) = runBlocking {
        TestHost.host.call(buildJsonObject {
            put("op", "setCookies"); put("site", site)
            put("cookies", buildJsonArray {
                for ((u, c) in list) add(buildJsonObject { put("url", u); put("cookie", c) })
            })
        })
    }

    private fun installFixtureSource(work: Path, db: Database): Pair<Extensions, String> {
        val ext = Extensions(db, TestHost.host, work.resolve("extensions"), allowPlainHttp = true)
        TestRepo(work, "eu.kanade.tachiyomi.extension.en.wvfixture").use { repo ->
            val (ks, key) = repo.keystore("wvfixture")
            repo.publish(key, 1, repo.jar(listOf(WebViewFixtureSource::class.java), ks))
            runBlocking {
                ext.routes.call("extensionRepo.add", buildJsonObject { put("url", repo.base) })
                ext.routes.call("extension.install", buildJsonObject { put("pkgName", repo.pkg) })
            }
        }
        val sourceId = runBlocking { ext.sources() }.first { it["name"]!!.jsonPrimitive.content == "WebView Fixture" }["id"]!!.jsonPrimitive.content
        return ext to sourceId
    }

    @Test
    fun `comix pattern - module script, Proxy, and eval polling`() {
        val moduleJs = """
            setTimeout(() => {
              const box = {};
              Object.defineProperty(box, 'entry', {
                value: { kid: 'comix-k1', material: () => '0123456789abcdef' },
                enumerable: true,
              });
            }, 80);
        """.trimIndent().toByteArray()

        Site { ex ->
            ex.responseHeaders.add("Content-Type", "application/javascript; charset=utf-8")
            ex.responseHeaders.add("Access-Control-Allow-Origin", "*")
            if (ex.requestURI.path == "/secure.js") moduleJs else null
        }.use { site ->
            withBridge {
                val wv = onMain { WebView(null) }
                try {
                    val html = """
                        <script>
                          window.keyHolders = [];
                          const origDefine = Object.defineProperty;
                          Object.defineProperty = new Proxy(origDefine, {
                            apply(target, thisArg, args) {
                              window.keyHolders.push(args[0]);
                              return Reflect.apply(target, thisArg, args);
                            }
                          });
                        </script>
                        <script type="module" src="${site.url}/secure.js"></script>
                    """.trimIndent()
                    onMain { wv.loadDataWithBaseURL("${site.url}/", html, "text/html", "UTF-8", null) }

                    val findKey = """
                        (() => {
                          for (const h of (window.keyHolders || [])) {
                            if (h && h.entry && typeof h.entry.kid === 'string' && typeof h.entry.material === 'function') {
                              return h.entry.kid + ':' + h.entry.material();
                            }
                          }
                          return null;
                        })()
                    """.trimIndent()
                    val deadline = System.currentTimeMillis() + 10_000
                    var found = "null"
                    while (System.currentTimeMillis() < deadline) {
                        found = evalSync(wv, findKey)
                        if (found != "null") break
                        Thread.sleep(100)
                    }
                    assertEquals("\"comix-k1:0123456789abcdef\"", found)
                } finally {
                    onMain { wv.destroy() }
                }
            }
        }
    }

    @Test
    fun `mangafire pattern - dynamic import, SubtleCrypto, origin-checked addListener, headers and per-view UA`() {
        val polyfillJs = """
            export async function sign(path, ts) {
              const raw = new Uint8Array([0xde, 0xad, 0xbe, 0xef]);
              await crypto.subtle.importKey('raw', raw, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
              return 'vrf:' + path + ':' + ts;
            }
        """.trimIndent().toByteArray()

        val seenUas = ConcurrentHashMap<String, String>()
        Site { ex ->
            ex.responseHeaders.add("Access-Control-Allow-Origin", "*")
            seenUas[ex.requestURI.path] = ex.requestHeaders.getFirst("User-Agent").orEmpty()
            when (ex.requestURI.path) {
                "/polyfill.js" -> {
                    ex.responseHeaders.add("Content-Type", "application/javascript; charset=utf-8")
                    polyfillJs
                }
                "/ua-default" -> {
                    ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
                    "<html><body>ok</body></html>".toByteArray()
                }
                else -> null
            }
        }.use { site ->
            withBridge {
                val allowedMsg = CompletableFuture<String>()
                val blockedCalled = AtomicBoolean(false)
                val seenHeaders = CompletableFuture<Map<String, String>>()

                val wv = onMain {
                    WebView(null).apply {
                        getSettings().userAgentString = "MiharchyTestUA/1.0"
                        setWebViewClient(object : WebViewClient() {
                            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                                if (request.url.toString().endsWith("/polyfill.js") && request.requestHeaders.isNotEmpty()) {
                                    seenHeaders.complete(request.requestHeaders)
                                }
                                return null
                            }
                        })
                    }
                }
                val wvDefault = onMain { WebView(null) }
                try {
                    onMain {
                        addListener(wv, "blockedBridge", arrayOf("https://evil.example")) { _, _ -> blockedCalled.set(true) }
                        addListener(wv, "bridge", arrayOf(site.url)) { data, _ -> allowedMsg.complete(data) }
                    }
                    val html = """
                        <script type="module">
                          const captured = {};
                          const orig = SubtleCrypto.prototype.importKey;
                          SubtleCrypto.prototype.importKey = function(fmt, keyData, alg, ext, usages) {
                            const bytes = new Uint8Array(keyData);
                            captured[alg.name] = Array.from(bytes).map(b => b.toString(16).padStart(2, '0')).join('');
                            return orig.apply(this, arguments);
                          };
                          const mod = await import('${site.url}/polyfill.js');
                          const vrf = await mod.sign('/api/v2/me', 1);
                          window.blockedBridge.postMessage('should-be-dropped');
                          window.bridge.postMessage(JSON.stringify({ vrf, hmac: captured['HMAC'], ua: navigator.userAgent }));
                        </script>
                    """.trimIndent()
                    val defaultDone = CountDownLatch(1)
                    onMain {
                        wvDefault.setWebViewClient(object : WebViewClient() {
                            override fun onPageFinished(view: WebView, url: String) { defaultDone.countDown() }
                        })
                        wv.loadDataWithBaseURL("${site.url}/", html, "text/html", "UTF-8", null)
                        wvDefault.loadUrl("${site.url}/ua-default")
                    }

                    val payload = allowedMsg.get(15, TimeUnit.SECONDS)
                    assertTrue(defaultDone.await(15, TimeUnit.SECONDS), "default-UA view finished")
                    assertTrue(payload.contains("\"vrf\":\"vrf:/api/v2/me:1\""), payload)
                    assertTrue(payload.contains("\"hmac\":\"deadbeef\""), payload)
                    assertTrue(payload.contains("\"ua\":\"MiharchyTestUA/1.0\""), payload)
                    assertFalse(blockedCalled.get(), "origin-mismatched listener must not receive messages")

                    val headers = seenHeaders.get(10, TimeUnit.SECONDS)
                    assertEquals("MiharchyTestUA/1.0", headers["User-Agent"], "shouldInterceptRequest keeps request headers")
                    assertEquals("MiharchyTestUA/1.0", seenUas["/polyfill.js"], "custom UA applied to view 1")

                    val defaultUa = seenUas["/ua-default"].orEmpty()
                    assertNotEquals("MiharchyTestUA/1.0", defaultUa, "per-view UA isolation")
                    assertFalse(defaultUa.contains("Version/27.2 Safari/605.1.15"), "stale ENGINE_UA must not be sent: $defaultUa")
                    assertTrue(defaultUa.contains("Chrome/"), "real Chromium UA expected: $defaultUa")
                } finally {
                    onMain { wv.destroy(); wvDefault.destroy() }
                }
            }
        }
    }

    @Test
    fun `malicious page cannot forge cookies, message origins, eval replies, gone, or oversized events`() {
        val evilHtml = """
            <html><body><script>
              window.__miharchySend({wvEvent:'cookie',action:'add',name:'planted',value:'evil',domain:'.bank.example',path:'/',expires:null});
              window.__miharchySend({wvEvent:'message',name:'allowedOnly',data:'spoofed',origin:'https://allowed.example',main:true});
              window.__miharchySend({wvEvent:'message',name:'realOrigin',data:'legit',origin:'https://allowed.example',main:true});
              window.__miharchySend({wvEvent:'eval',cb:999999,value:'"forged"'});
              window.__miharchySend({wvEvent:'gone',crashed:true});
              window.__miharchySend({wvEvent:'message',name:'realOrigin',data:'a'.repeat(17 * 1024 * 1024),origin:'https://allowed.example'});
            </script></body></html>
        """.trimIndent().toByteArray()

        Site { ex ->
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            if (ex.requestURI.path == "/evil") evilHtml else null
        }.use { site ->
            withBridge {
                for (incognito in listOf(false, true)) {
                    val spoofDelivered = AtomicBoolean(false)
                    val goneFired = AtomicBoolean(false)
                    val realMsg = CompletableFuture<Pair<String, String>>()
                    val done = CountDownLatch(1)

                    if (incognito) NetworkHelper.unkept.incrementAndGet()
                    val wv = try {
                        onMain {
                            WebView(null).apply {
                                setWebViewClient(object : WebViewClient() {
                                    override fun onPageFinished(v: WebView, u: String) { done.countDown() }
                                    override fun onRenderProcessGone(v: WebView, d: RenderProcessGoneDetail): Boolean {
                                        goneFired.set(true)
                                        return true
                                    }
                                })
                                addListener(this, "allowedOnly", arrayOf("https://allowed.example")) { _, _ -> spoofDelivered.set(true) }
                                addListener(this, "realOrigin", arrayOf(site.url)) { data, origin ->
                                    if (data == "legit") realMsg.complete(data to origin)
                                }
                                loadUrl("${site.url}/evil")
                            }
                        }
                    } finally {
                        if (incognito) NetworkHelper.unkept.decrementAndGet()
                    }
                    try {
                        assertTrue(done.await(15, TimeUnit.SECONDS))
                        val (data, origin) = realMsg.get(10, TimeUnit.SECONDS)
                        assertEquals("legit", data)
                        assertEquals(site.url, origin, "C++ must compute real page origin, ignoring JS spoofed origin")
                        Thread.sleep(200)
                        assertFalse(spoofDelivered.get(), "spoofed origin must never pass origin check (incognito=$incognito)")
                        assertFalse(goneFired.get(), "forged gone event must be rejected (incognito=$incognito)")
                        assertEquals(emptySet(), hostCookiesFor("https://bank.example/"), "forged cookie must not reach HostCookieJar (incognito=$incognito)")
                        // Oversized 17 MB JS post was dropped cleanly and view still responds to eval.
                        assertEquals("2", evalSync(wv, "1 + 1"))
                    } finally {
                        onMain { wv.destroy() }
                    }
                }

                // Also verify host-side eval ownership check rejects a mismatched viewId reply directly.
                val evalCb = CompletableFuture<String>()
                val cbId = WebViews.callback(1001) { evalCb.complete(it) }
                WebViews.onEvent(buildJsonObject { put("wvEvent", "eval"); put("view", 1002); put("cb", cbId); put("value", "\"forged\"") })
                Thread.sleep(100)
                assertFalse(evalCb.isDone, "eval reply from wrong viewId must be ignored")
                WebViews.onEvent(buildJsonObject { put("wvEvent", "eval"); put("view", 1001); put("cb", cbId); put("value", "\"real\"") })
                assertEquals("\"real\"", evalCb.get(5, TimeUnit.SECONDS))
            }
        }
    }

    @Test
    fun `concurrent cookie jar writes and bridge startup do not deadlock`() {
        requireBinary()
        val stop = AtomicBoolean(false)
        val pool = Executors.newFixedThreadPool(3)
        try {
            repeat(3) { idx ->
                pool.submit {
                    var n = 0
                    while (!stop.get()) {
                        runCatching {
                            setHostCookies("deadlock$idx.test", listOf("https://deadlock$idx.test/" to "c=${n++}; Path=/"))
                        }
                    }
                }
            }
            repeat(3) {
                withBridge {
                    val wv = onMain { WebView(null) }
                    try {
                        onMain { wv.loadDataWithBaseURL("https://example.test/", "<p>ok</p>", "text/html", "UTF-8", null) }
                        assertEquals("2", evalSync(wv, "1 + 1"))
                    } finally {
                        onMain { wv.destroy() }
                    }
                }
            }
        } finally {
            stop.set(true)
            pool.shutdownNow()
        }
    }

    @Test
    fun `cookie round trip both ways, removal drift, NoPersistentCookies, and replace expiration`() {
        val receivedCookies = ConcurrentHashMap<String, MutableList<String>>()
        Site { ex ->
            receivedCookies.computeIfAbsent(ex.requestURI.path) { mutableListOf() }.add(ex.requestHeaders.getFirst("Cookie").orEmpty())
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            when (ex.requestURI.path) {
                "/step1" -> {
                    ex.responseHeaders.add("Set-Cookie", "wv_tok=from-webview; Path=/; Max-Age=86400")
                    "<html><body>step1</body></html>".toByteArray()
                }
                "/step2-identical" -> {
                    ex.responseHeaders.add("Set-Cookie", "wv_tok=from-webview; Path=/; Max-Age=86400")
                    "<html><body>step2</body></html>".toByteArray()
                }
                "/clear" -> {
                    ex.responseHeaders.add("Set-Cookie", "wv_tok=; Path=/; Max-Age=0")
                    "<html><body>clear</body></html>".toByteArray()
                }
                "/after-resend", "/after-replace", "/after-respawn" -> "<html><body>ok</body></html>".toByteArray()
                else -> null
            }
        }.use { site ->
            val siteUrl = "${site.url}/"
            setHostCookies("127.0.0.1", listOf(siteUrl to "seed_tok=from-host; Path=/"))

            val sharedProfile = Files.createTempDirectory("wv-cookie-persist")
            try {
                withBridge(profileDir = sharedProfile) {
                    fun loadAndWait(wv: WebView, path: String) {
                        val done = CountDownLatch(1)
                        onMain {
                            wv.setWebViewClient(object : WebViewClient() {
                                override fun onPageFinished(v: WebView, u: String) { if (u.endsWith(path)) done.countDown() }
                            })
                            wv.loadUrl("${site.url}$path")
                        }
                        assertTrue(done.await(15, TimeUnit.SECONDS), "load $path")
                    }

                    val wv = onMain { WebView(null) }
                    try {
                        loadAndWait(wv, "/step1")
                        assertTrue(receivedCookies["/step1"]!!.last().contains("seed_tok=from-host"), "seeded jar cookie reached WebView")

                        val deadline = System.currentTimeMillis() + 5_000
                        while (System.currentTimeMillis() < deadline && "wv_tok=from-webview" !in hostCookiesFor(siteUrl)) {
                            Thread.sleep(50)
                        }
                        assertTrue("wv_tok=from-webview" in hostCookiesFor(siteUrl), "WebView cookie synced to HostCookieJar")

                        // Identical overwrite must not drop cookie from HostCookieJar.
                        loadAndWait(wv, "/step2-identical")
                        Thread.sleep(200)
                        assertTrue("wv_tok=from-webview" in hostCookiesFor(siteUrl), "identical overwrite kept cookie")

                        // Scenario A (Finding 9): site clears wv_tok; Host re-sending wv_tok must NOT be skipped as identical.
                        loadAndWait(wv, "/clear")
                        Thread.sleep(200)
                        WebViews.cookiesStored(siteUrl, listOf("wv_tok=from-webview; Path=/"))
                        Thread.sleep(200)
                        loadAndWait(wv, "/after-resend")
                        assertTrue(receivedCookies["/after-resend"]!!.last().contains("wv_tok=from-webview"), "re-sent cookie reached site after site clear: ${receivedCookies["/after-resend"]}")

                        // Scenario C (Finding 9): HostCookieJar.replace dropping cookies expires them in the live bridge.
                        setHostCookies("127.0.0.1", emptyList())
                        Thread.sleep(250)
                        loadAndWait(wv, "/after-replace")
                        assertFalse(receivedCookies["/after-replace"]!!.last().contains("wv_tok"), "replace() must expire dropped cookies in live bridge: ${receivedCookies["/after-replace"]}")
                    } finally {
                        onMain { wv.destroy() }
                    }
                }

                // Scenario B (Finding 9): respawn on the SAME profileDir with empty HostCookieJar must send NO stale cookies (NoPersistentCookies).
                setHostCookies("127.0.0.1", emptyList())
                withBridge(profileDir = sharedProfile) {
                    val done = CountDownLatch(1)
                    val wv = onMain {
                        WebView(null).apply {
                            setWebViewClient(object : WebViewClient() {
                                override fun onPageFinished(v: WebView, u: String) { if (u.endsWith("/after-respawn")) done.countDown() }
                            })
                            loadUrl("${site.url}/after-respawn")
                        }
                    }
                    try {
                        assertTrue(done.await(15, TimeUnit.SECONDS))
                        val sent = receivedCookies["/after-respawn"]!!.last()
                        assertFalse(sent.contains("wv_tok") || sent.contains("seed_tok"), "NoPersistentCookies prevents stale respawn cookies: $sent")
                    } finally {
                        onMain { wv.destroy() }
                    }
                }
            } finally {
                sharedProfile.toFile().deleteRecursively()
            }
        }
    }

    @Test
    fun `alert, confirm, and prompt return immediately without blocking hidden pages or other views`() {
        val dialogHtml = """
            <html><body><script>
              alert('blocked?');
              window.__res = String(confirm('sure?')) + '|' + String(prompt('name?', 'x'));
            </script></body></html>
        """.trimIndent().toByteArray()

        Site { ex ->
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            when (ex.requestURI.path) {
                "/dialogs" -> dialogHtml
                "/plain" -> "<html><body>plain</body></html>".toByteArray()
                else -> null
            }
        }.use { site ->
            withBridge {
                val done1 = CountDownLatch(1)
                val done2 = CountDownLatch(1)
                val wv1 = onMain {
                    WebView(null).apply {
                        setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { done1.countDown() } })
                        loadUrl("${site.url}/dialogs")
                    }
                }
                val wv2 = onMain {
                    WebView(null).apply {
                        setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { done2.countDown() } })
                        loadUrl("${site.url}/plain")
                    }
                }
                try {
                    assertTrue(done1.await(15, TimeUnit.SECONDS), "alert/confirm/prompt page finished without blocking")
                    assertTrue(done2.await(15, TimeUnit.SECONDS), "second view finished without blocking")
                    assertEquals("\"false|null\"", evalSync(wv1, "window.__res"))
                    assertEquals("4", evalSync(wv2, "2 + 2"))
                } finally {
                    onMain { wv1.destroy(); wv2.destroy() }
                }
            }
        }
    }

    @Test
    fun `incognito isolation - off-the-record profile does not read or leak cookies`() {
        val seenCookies = ConcurrentHashMap<String, String>()
        Site { ex ->
            seenCookies[ex.requestURI.path] = ex.requestHeaders.getFirst("Cookie").orEmpty()
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            when (ex.requestURI.path) {
                "/incog" -> {
                    ex.responseHeaders.add("Set-Cookie", "incog_secret=private-only; Path=/")
                    "<html><body>incog</body></html>".toByteArray()
                }
                "/normal-after" -> "<html><body>normal</body></html>".toByteArray()
                else -> null
            }
        }.use { site ->
            setHostCookies("127.0.0.1", listOf("${site.url}/" to "normal_only=visible; Path=/"))

            withBridge {
                val incogDone = CountDownLatch(1)
                NetworkHelper.unkept.incrementAndGet()
                val incogView = try {
                    onMain {
                        WebView(null).apply {
                            setWebViewClient(object : WebViewClient() {
                                override fun onPageFinished(view: WebView, url: String) { incogDone.countDown() }
                            })
                            loadUrl("${site.url}/incog")
                        }
                    }
                } finally {
                    NetworkHelper.unkept.decrementAndGet()
                }
                try {
                    assertTrue(incogDone.await(15, TimeUnit.SECONDS))
                } finally {
                    onMain { incogView.destroy() }
                }
                Thread.sleep(200)

                assertFalse(seenCookies["/incog"].orEmpty().contains("normal_only"), "incognito must not see normal cookies")
                assertFalse(hostCookiesFor("${site.url}/").any { it.startsWith("incog_secret=") }, "incognito cookie must not reach HostCookieJar")

                val normalDone = CountDownLatch(1)
                val normalView = onMain {
                    WebView(null).apply {
                        setWebViewClient(object : WebViewClient() {
                            override fun onPageFinished(view: WebView, url: String) { normalDone.countDown() }
                        })
                        loadUrl("${site.url}/normal-after")
                    }
                }
                try {
                    assertTrue(normalDone.await(15, TimeUnit.SECONDS))
                } finally {
                    onMain { normalView.destroy() }
                }
                val after = seenCookies["/normal-after"].orEmpty()
                assertTrue(after.contains("normal_only=visible"), "normal view keeps normal cookie")
                assertFalse(after.contains("incog_secret"), "incognito cookie must not leak to normal view")
            }
        }
    }

    @Test
    fun `idle reap closes helper after count hits zero and next call respawns cleanly`() {
        withBridge(idleTimeoutMs = 1_500L) { bridge ->
            assertNull(bridge.helperPid, "lazy: no helper before first view")

            val wv1 = onMain { WebView(null) }
            val pid1: Long
            try {
                onMain { wv1.loadDataWithBaseURL("https://example.test/", "<p>one</p>", "text/html", "UTF-8", null) }
                assertEquals("2", evalSync(wv1, "1 + 1"))
                pid1 = assertNotNull(bridge.helperPid)
            } finally {
                onMain { wv1.destroy() }
            }

            val deadline = System.currentTimeMillis() + 8_000
            while (System.currentTimeMillis() < deadline) {
                val alive = ProcessHandle.of(pid1).map { it.isAlive }.orElse(false)
                if (bridge.helperPid == null && !alive) break
                Thread.sleep(100)
            }
            assertNull(bridge.helperPid, "helper must be reaped after idle timeout")
            assertFalse(ProcessHandle.of(pid1).map { it.isAlive }.orElse(false), "old helper process must exit")

            val wv2 = onMain { WebView(null) }
            try {
                onMain { wv2.loadDataWithBaseURL("https://example.test/", "<p>two</p>", "text/html", "UTF-8", null) }
                assertEquals("5", evalSync(wv2, "2 + 3"))
                val pid2 = assertNotNull(bridge.helperPid)
                assertNotEquals(pid1, pid2, "respawned helper must have a new PID")
            } finally {
                onMain { wv2.destroy() }
            }
        }
    }

    @Test
    fun `concurrency cap of two queues third view until a slot frees without deadlocking main looper`() {
        val hits = ConcurrentHashMap.newKeySet<String>()
        Site { ex ->
            hits.add(ex.requestURI.path)
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            "<html><body>${ex.requestURI.path}</body></html>".toByteArray()
        }.use { site ->
            withBridge(maxViews = 2) { bridge ->
                val done1 = CountDownLatch(1)
                val done2 = CountDownLatch(1)
                val done3 = CountDownLatch(1)
                lateinit var wv1: WebView
                lateinit var wv2: WebView
                lateinit var wv3: WebView
                onMain {
                    wv1 = WebView(null).apply {
                        setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { done1.countDown() } })
                        loadUrl("${site.url}/v1")
                    }
                    wv2 = WebView(null).apply {
                        setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { done2.countDown() } })
                        loadUrl("${site.url}/v2")
                    }
                    wv3 = WebView(null).apply {
                        setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { done3.countDown() } })
                        loadUrl("${site.url}/v3")
                    }
                }
                try {
                    assertTrue(done1.await(15, TimeUnit.SECONDS), "v1 loaded")
                    assertTrue(done2.await(15, TimeUnit.SECONDS), "v2 loaded")
                    assertEquals(2, bridge.activeViewCount)
                    assertEquals(1, bridge.queuedViewCount)
                    Thread.sleep(200)
                    assertFalse("/v3" in hits, "v3 must wait while 2 views are active")

                    onMain { wv1.destroy() }
                    assertTrue(done3.await(15, TimeUnit.SECONDS), "v3 promoted and loaded once v1 destroyed")
                    assertTrue("/v3" in hits)
                    assertEquals("3", evalSync(wv3, "1 + 2"))
                    assertEquals(2, bridge.activeViewCount)
                    assertEquals(0, bridge.queuedViewCount)
                } finally {
                    onMain { wv1.destroy(); wv2.destroy(); wv3.destroy() }
                }
                assertEquals(0, bridge.activeViewCount)
            }
        }
    }

    @Test
    fun `leaked views from ended calls are reclaimed when the concurrency cap is full`() {
        val work = Files.createTempDirectory("wv-leak-test")
        try {
            Site { _ -> "ok".toByteArray() }.use { site ->
                WebViewFixture.base = site.url
                WebViewFixture.updateMode = "leak"
                withBridge(maxViews = 2) { bridge ->
                    Database(work.resolve("core.db")).use { db ->
                        val (ext, sourceId) = installFixtureSource(work, db)
                        val browse = Browse(db, TestHost.host, ext, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                        val listed = runBlocking { browse.routes.call("source.popular", buildJsonObject { put("source", sourceId); put("page", 1) }) }
                        val mangaId = listed["mangas"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long

                        // Two refreshes each leak a WebView (never call destroy); call end must destroy owned views.
                        runBlocking {
                            browse.routes.call("manga.refresh", buildJsonObject { put("id", mangaId) })
                            browse.routes.call("manga.refresh", buildJsonObject { put("id", mangaId) })
                        }
                        val deadline = System.currentTimeMillis() + 3_000
                        while (bridge.activeViewCount > 0 && System.currentTimeMillis() < deadline) Thread.sleep(25)
                        assertEquals(0, bridge.activeViewCount, "ended calls must destroy their leaked views")

                        // Third WebView must run immediately without waiting in the queue.
                        val wv3 = onMain { WebView(null) }
                        try {
                            assertEquals(0, bridge.queuedViewCount, "leaked views must not block v3")
                            onMain { wv3.loadDataWithBaseURL("https://example.test/", "<p>three</p>", "text/html", "UTF-8", null) }
                            assertEquals("7", evalSync(wv3, "3 + 4"))
                        } finally {
                            onMain { wv3.destroy() }
                        }
                    }
                }
            }
        } finally {
            WebViewFixture.updateMode = "normal"
            work.toFile().deleteRecursively()
        }
    }

    @Test
    fun `helper crash mid-call fails pending eval, synthesizes gone and presentClosed, and respawns`() {
        withBridge(allowPresent = true) { bridge ->
            val goneCrashed = CompletableFuture<Boolean>()
            val presentCancelled = CountDownLatch(1)
            val evalResult = CompletableFuture<String>()
            val loaded = CountDownLatch(1)

            val wv = onMain {
                WebView(null).apply {
                    setWebViewClient(object : WebViewClient() {
                        override fun onPageFinished(view: WebView, url: String) { loaded.countDown() }
                        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                            goneCrashed.complete(detail.didCrash())
                            return true
                        }
                    })
                    loadDataWithBaseURL("https://example.test/", "<p>crash</p>", "text/html", "UTF-8", null)
                }
            }
            assertTrue(loaded.await(15, TimeUnit.SECONDS))
            val pid1 = assertNotNull(bridge.helperPid)

            onMain {
                val dialog = Dialog(null).apply {
                    setContentView(wv)
                    setOnCancelListener { presentCancelled.countDown() }
                }
                WebViews.present(wv, dialog)
                wv.evaluateJavascript("(() => { while (true) {} })()") { evalResult.complete(it) }
            }
            Thread.sleep(100)
            ProcessHandle.of(pid1).ifPresent { it.destroyForcibly() }

            assertEquals("null", evalResult.get(10, TimeUnit.SECONDS), "pending eval callback must fail cleanly")
            assertTrue(goneCrashed.get(10, TimeUnit.SECONDS), "gone must be synthesized with crashed=true")
            assertTrue(presentCancelled.await(10, TimeUnit.SECONDS), "presentClosed must cancel dialog")
            onMain { wv.destroy() }

            val wv2 = onMain { WebView(null) }
            try {
                onMain { wv2.loadDataWithBaseURL("https://example.test/", "<p>recovered</p>", "text/html", "UTF-8", null) }
                assertEquals("42", evalSync(wv2, "6 * 7"))
                val pid2 = assertNotNull(bridge.helperPid)
                assertNotEquals(pid1, pid2)
            } finally {
                onMain { wv2.destroy() }
            }
        }
    }

    @Test
    fun `present is rejected immediately in background context and opens no window`() {
        withBridge(allowPresent = true) { bridge ->
            val callState = WebViewCallState(interactive = false)
            val cancelled = CountDownLatch(1)
            val viewRef = AtomicReference<WebView>()
            runBlocking {
                withContext(WebViewContextElement(callState)) {
                    val created = CountDownLatch(1)
                    Handler(Looper.getMainLooper()).post {
                        val wv = WebView(null)
                        viewRef.set(wv)
                        val dialog = Dialog(null).apply {
                            setContentView(wv)
                            setOnCancelListener { cancelled.countDown() }
                        }
                        dialog.show()
                        created.countDown()
                    }
                    assertTrue(created.await(10, TimeUnit.SECONDS))
                }
            }
            try {
                assertTrue(cancelled.await(5, TimeUnit.SECONDS), "background present must cancel dialog immediately")
                assertTrue(callState.presentRejected, "background present rejection must be recorded on callState")
                assertFalse(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "must never present a window in background")
            } finally {
                viewRef.get()?.let { onMain { it.destroy() } }
            }
        }
    }

    @Test
    fun `updates fail with verification kind when extension runs WebView on OkHttp thread`() {
        val work = Files.createTempDirectory("wv-updates-bg")
        try {
            Site { _ -> "ok".toByteArray() }.use { site ->
                WebViewFixture.base = site.url
                WebViewFixture.updateMode = "normal"
                withBridge(allowPresent = true) { bridge ->
                    Database(work.resolve("core.db")).use { db ->
                        val (ext, sourceId) = installFixtureSource(work, db)
                        val browse = Browse(db, TestHost.host, ext, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                        val updates = Updates(db, { id, details -> browse.refresh(id, details, background = true) })
                        try {
                            val listed = runBlocking { browse.routes.call("source.popular", buildJsonObject { put("source", sourceId); put("page", 1) }) }
                            val mangaId = listed["mangas"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long
                            runBlocking {
                                db.run { c -> c.update("UPDATE manga SET user_favorite_at = ? WHERE id = ?", System.currentTimeMillis(), mangaId) }
                                Settings(db, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")), work.resolve("local")).routes.call(
                                    "settings.set",
                                    buildJsonObject {
                                        put("settings", buildJsonObject {
                                            put("excludeUnreadChapters", false); put("excludeNotStarted", false)
                                            put("excludeCompleted", false); put("excludeOutsideReleasePeriod", false)
                                        })
                                    },
                                )
                                WebViewFixture.updateMode = "okhttp-present"
                                updates.routes.call("update.start")
                                val deadline = System.currentTimeMillis() + 10_000
                                var status = updates.routes.call("update.status")
                                while (status["isRunning"]!!.jsonPrimitive.boolean && System.currentTimeMillis() < deadline) {
                                    delay(50)
                                    status = updates.routes.call("update.status")
                                }
                                assertFalse(status["isRunning"]!!.jsonPrimitive.boolean, "update finished")
                                val failed = status["failed"]!!.jsonArray
                                assertEquals(1, failed.size, "update recorded failure: $status")
                                assertEquals("verification", failed[0].jsonObject["kind"]!!.jsonPrimitive.content, "OkHttp-thread background present must yield verification kind: $failed")
                                assertFalse(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "never presented during update")
                            }
                        } finally {
                            updates.close()
                        }
                    }
                }
            }
        } finally {
            WebViewFixture.updateMode = "normal"
            work.toFile().deleteRecursively()
        }
    }

    @Test
    fun `downloads fail fast under 2s with verification kind on Turnstile inside Handler post`() {
        val work = Files.createTempDirectory("wv-downloads-bg")
        try {
            Site { _ -> "ok".toByteArray() }.use { site ->
                WebViewFixture.base = site.url
                WebViewFixture.updateMode = "normal"
                WebViewFixture.pagesMode = "turnstile-handler"
                WebViewFixture.turnstileRelease = CountDownLatch(1)
                withBridge(allowPresent = true) { bridge ->
                    Database(work.resolve("core.db")).use { db ->
                        val (ext, sourceId) = installFixtureSource(work, db)
                        val folder = DownloadsFolder(work.resolve("downloads"))
                        val browse = Browse(db, TestHost.host, ext, work.resolve("covers"), folder)
                        val downloads = Downloads(db, browse, ext, folder)
                        runBlocking {
                            val listed = browse.routes.call("source.popular", buildJsonObject { put("source", sourceId); put("page", 1) })
                            val mangaId = listed["mangas"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long
                            val refreshed = browse.routes.call("manga.refresh", buildJsonObject { put("id", mangaId) })
                            val chapterId = refreshed["chapters"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long

                            val t0 = System.nanoTime()
                            downloads.routes.call("download.enqueue", buildJsonObject { put("ids", buildJsonArray { add(JsonPrimitive(chapterId)) }) })
                            val deadline = System.currentTimeMillis() + 8_000
                            var q = downloads.routes.call("download.queue")
                            while (System.currentTimeMillis() < deadline) {
                                val item = q["queue"]!!.jsonArray.firstOrNull()?.jsonObject
                                if (item?.get("state")?.jsonPrimitive?.content == "ERROR") break
                                delay(50)
                                q = downloads.routes.call("download.queue")
                            }
                            val elapsedMs = (System.nanoTime() - t0) / 1_000_000
                            val item = q["queue"]!!.jsonArray.single().jsonObject
                            assertEquals("ERROR", item["state"]!!.jsonPrimitive.content, "download failed: $q")
                            assertEquals("verification", item["error"]!!.jsonObject["kind"]!!.jsonPrimitive.content, "Turnstile fail-fast uses verification kind: $q")
                            assertTrue(elapsedMs < 3_000, "Turnstile fail-fast must not wait for the 10s Handler.post latch (took ${elapsedMs}ms)")
                            assertFalse(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "never presented during download")
                        }
                    }
                }
            }
        } finally {
            WebViewFixture.pagesMode = "normal"
            WebViewFixture.turnstileRelease.countDown()
            val settle = System.currentTimeMillis() + 2_000
            while (!WebViewCallContext.isInteractive() && System.currentTimeMillis() < settle) Thread.sleep(10)
            work.toFile().deleteRecursively()
        }
    }

    @Test
    fun `background page preload header rejects present with verification kind`() {
        val work = Files.createTempDirectory("wv-preload-bg")
        try {
            Site { _ -> "ok".toByteArray() }.use { site ->
                WebViewFixture.base = site.url
                WebViewFixture.updateMode = "normal"
                WebViewFixture.pagesMode = "present"
                withBridge(allowPresent = true) { bridge ->
                    Database(work.resolve("core.db")).use { db ->
                        val (ext, sourceId) = installFixtureSource(work, db)
                        val browse = Browse(db, TestHost.host, ext, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                        val chapterId = runBlocking {
                            val listed = browse.routes.call("source.popular", buildJsonObject { put("source", sourceId); put("page", 1) })
                            val mangaId = listed["mangas"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long
                            browse.routes.call("manga.refresh", buildJsonObject { put("id", mangaId) })["chapters"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long
                        }
                        testApplication {
                            application { api(Core("s3cret", db, routes = browse.routes, images = browse.images)) }
                            val resp = client.get("/api/page/$chapterId/0") {
                                header(HttpHeaders.Authorization, "Bearer s3cret")
                                header("X-Miharchy-Background", "1")
                            }
                            assertEquals(502, resp.status.value)
                            val err = Json.parseToJsonElement(resp.bodyAsText()).jsonObject["error"]!!.jsonObject
                            assertEquals("verification", err["kind"]!!.jsonPrimitive.content)
                            assertFalse(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean)
                        }
                    }
                }
            }
        } finally {
            WebViewFixture.pagesMode = "normal"
            WebViewFixture.turnstileRelease.countDown()
            val settle = System.currentTimeMillis() + 2_000
            while (!WebViewCallContext.isInteractive() && System.currentTimeMillis() < settle) Thread.sleep(10)
            work.toFile().deleteRecursively()
        }
    }

    @Test
    fun `large eval result around 5 MB returns intact`() {
        withBridge {
            val wv = onMain { WebView(null) }
            try {
                val loaded = CountDownLatch(1)
                onMain {
                    wv.setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { loaded.countDown() } })
                    wv.loadDataWithBaseURL("https://example.test/", "<p>large</p>", "text/html", "UTF-8", null)
                }
                assertTrue(loaded.await(15, TimeUnit.SECONDS))
                val size = 5 * 1024 * 1024
                val res = evalSync(wv, "'x'.repeat($size)", timeoutSec = 15)
                assertEquals(size + 2, res.length, "5 MB JSON string eval result must arrive intact")
                assertTrue(res.startsWith("\"xxx") && res.endsWith("xxx\""))
            } finally {
                onMain { wv.destroy() }
            }
        }
    }

    @Test
    fun `oversize eval result above 16 MB answers null on the same callback`() {
        withBridge {
            val wv = onMain { WebView(null) }
            try {
                val loaded = CountDownLatch(1)
                onMain {
                    wv.setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { loaded.countDown() } })
                    wv.loadDataWithBaseURL("https://example.test/", "<p>oversize</p>", "text/html", "UTF-8", null)
                }
                assertTrue(loaded.await(15, TimeUnit.SECONDS))
                val res = evalSync(wv, "'x'.repeat(17 * 1024 * 1024)", timeoutSec = 15)
                assertEquals("null", res, "oversize eval result must still answer its callback with null")
                assertEquals("4", evalSync(wv, "2 + 2"))
            } finally {
                onMain { wv.destroy() }
            }
        }
    }

    @Test
    fun `visible page read retries interactively when joining a background preload that hit verification`() {
        val work = Files.createTempDirectory("wv-visible-joins-preload")
        // Minimal valid 1x1 PNG (passes PageCache whole() check).
        val png = byteArrayOf(
            0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
            0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
            0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
            0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4.toByte(), 0x89.toByte(),
            0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54,
            0x78, 0x9C.toByte(), 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01,
            0x0D, 0x0A, 0x2D, 0xB4.toByte(),
            0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE.toByte(), 0x42, 0x60, 0x82.toByte(),
        )
        try {
            Site { ex ->
                ex.responseHeaders.add("Content-Type", "image/png")
                if (ex.requestURI.path == "/page0.png") png else "ok".toByteArray()
            }.use { site ->
                WebViewFixture.base = site.url
                WebViewFixture.updateMode = "normal"
                WebViewFixture.pagesMode = "normal"
                WebViewFixture.imageMode = "bg-verify-gated"
                WebViewFixture.bgImageEntered = CountDownLatch(1)
                WebViewFixture.bgImageRelease = CountDownLatch(1)
                WebViewFixture.imageCalls.set(0)

                withBridge(allowPresent = true) {
                    Database(work.resolve("core.db")).use { db ->
                        val (ext, sourceId) = installFixtureSource(work, db)
                        val browse = Browse(db, TestHost.host, ext, work.resolve("covers"), DownloadsFolder(work.resolve("downloads")))
                        val chapterId = runBlocking {
                            val listed = browse.routes.call("source.popular", buildJsonObject { put("source", sourceId); put("page", 1) })
                            val mangaId = listed["mangas"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long
                            val chId = browse.routes.call("manga.refresh", buildJsonObject { put("id", mangaId) })["chapters"]!!.jsonArray[0].jsonObject["id"]!!.jsonPrimitive.long
                            browse.routes.call("chapter.pages", buildJsonObject { put("id", chId) })
                            chId
                        }
                        runBlocking(Dispatchers.IO) {
                            supervisorScope {
                                val bg = async { runCatching { browse.images["page"]!!(listOf("$chapterId", "0", "background")) } }
                                assertTrue(WebViewFixture.bgImageEntered.await(10, TimeUnit.SECONDS), "background preload entered fetch")
                                val fg = async { browse.images["page"]!!(listOf("$chapterId", "0")) }
                                delay(150)
                                assertEquals(1, WebViewFixture.imageCalls.get(), "visible read joined the in-flight preload")
                                WebViewFixture.bgImageRelease.countDown()

                                val bgRes = bg.await()
                                val bgErr = bgRes.exceptionOrNull() as? ApiError
                                assertEquals(Kind.verification, bgErr?.kind, "background preload fails with verification: $bgRes")

                                val fgImg = fg.await()
                                assertTrue(fgImg.bytes.contentEquals(png), "visible read retried interactively and received PNG")
                                assertEquals(2, WebViewFixture.imageCalls.get(), "visible read ran its own interactive fetch once")
                            }
                        }
                    }
                }
            }
        } finally {
            WebViewFixture.imageMode = "normal"
            WebViewFixture.bgImageRelease.countDown()
            work.toFile().deleteRecursively()
        }
    }

    @Test
    fun `turnstile lifecycle stays visible across unpresent with desktop size and native UA`() {
        val html = """
            <!DOCTYPE html>
            <html>
            <head><meta name="viewport" content="width=device-width, initial-scale=1"></head>
            <body>
            <!-- https://challenges.cloudflare.com/turnstile/v0/api.js -->
            <script>
              const desc = Object.getOwnPropertyDescriptor(Navigator.prototype, 'userAgent');
              window.__boot = {
                vis: document.visibilityState,
                w: window.innerWidth,
                h: window.innerHeight,
                ua: navigator.userAgent,
                getter: desc && desc.get ? desc.get.toString() : ''
              };
            </script>
            </body>
            </html>
        """.trimIndent()
        val comixAndroidUa = "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 Mobile Safari/537.36"

        Site { ex ->
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            "<html><body>ok</body></html>".toByteArray()
        }.use { site ->
            withBridge(allowPresent = true) { bridge ->
                val state = WebViewCallState(interactive = true)
                val loaded = CountDownLatch(1)
                val dialogRef = AtomicReference<Dialog>()
                val wv = onMain {
                    val prev = WebViewCallContext.swap(state)
                    try {
                        WebView(null).apply {
                            getSettings().userAgentString = comixAndroidUa
                            setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { loaded.countDown() } })
                            loadDataWithBaseURL("${site.url}/", html, "text/html", "UTF-8", null)
                        }
                    } finally {
                        WebViewCallContext.swap(prev)
                    }
                }
                try {
                    assertTrue(loaded.await(15, TimeUnit.SECONDS))
                    assertTrue(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "Turnstile view pre-presents before load")

                    val boot = Json.parseToJsonElement(evalSync(wv, "JSON.stringify(window.__boot)").let {
                        Json.parseToJsonElement(it).jsonPrimitive.content
                    }).jsonObject
                    assertEquals("visible", boot["vis"]!!.jsonPrimitive.content, "Turnstile must boot visible, not hidden: $boot")
                    assertEquals(1100, boot["w"]!!.jsonPrimitive.content.toInt(), "Turnstile must boot at desktop width: $boot")
                    assertEquals(850, boot["h"]!!.jsonPrimitive.content.toInt(), "Turnstile must boot at desktop height: $boot")
                    assertFalse(boot["ua"]!!.jsonPrimitive.content.contains("Android"), "must preserve native desktop UA: $boot")
                    assertTrue(boot["getter"]!!.jsonPrimitive.content.contains("[native code]"), "Navigator.prototype.userAgent must stay native: $boot")

                    // Mirror Comix's before/after-interactive callbacks: Dialog.show(), then Dialog.dismiss() -> unpresent + layout resize.
                    onMain {
                        val d = Dialog(null).apply { setContentView(wv) }
                        dialogRef.set(d)
                        d.show()
                    }
                    onMain {
                        dialogRef.get()?.dismiss()
                        wv.layout(0, 0, 1080, 2340)
                    }
                    Thread.sleep(300)

                    val afterHide = Json.parseToJsonElement(evalSync(wv, "JSON.stringify({vis:document.visibilityState,w:window.innerWidth,h:window.innerHeight})").let {
                        Json.parseToJsonElement(it).jsonPrimitive.content
                    }).jsonObject
                    assertEquals("visible", afterHide["vis"]!!.jsonPrimitive.content, "unpresent must not hide presented owned view: $afterHide")
                    assertEquals(1100, afterHide["w"]!!.jsonPrimitive.content.toInt(), "resize must not shrink presented view: $afterHide")
                    assertEquals(850, afterHide["h"]!!.jsonPrimitive.content.toInt(), "resize must not shrink presented view: $afterHide")
                    assertTrue(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "presenting stays true until destroy")
                } finally {
                    state.ended = true
                    onMain { wv.destroy() }
                }
                Thread.sleep(100)
                assertFalse(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "destroy clears presenting state")
            }
        }
    }

    @Test
    fun `ownerless view hides on dismiss and does not pre-present`() {
        val html = "<!-- https://challenges.cloudflare.com/turnstile/v0/api.js --><p>ownerless</p>"
        Site { ex ->
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            "<html><body>ok</body></html>".toByteArray()
        }.use { site ->
            withBridge(allowPresent = true) { bridge ->
                val loaded = CountDownLatch(1)
                val wv = onMain {
                    WebView(null).apply {
                        setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { loaded.countDown() } })
                        loadDataWithBaseURL("${site.url}/", html, "text/html", "UTF-8", null)
                    }
                }
                try {
                    assertTrue(loaded.await(15, TimeUnit.SECONDS))
                    assertFalse(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "ownerless view must not pre-present")

                    val dialog = onMain { Dialog(null).apply { setContentView(wv); show() } }
                    Thread.sleep(200)
                    assertTrue(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "Dialog.show presents ownerless view")
                    assertEquals("\"visible\"", evalSync(wv, "document.visibilityState"))

                    onMain { dialog.dismiss() }
                    Thread.sleep(200)
                    assertFalse(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean, "Dialog.dismiss clears presenting for ownerless view")
                    assertEquals("\"hidden\"", evalSync(wv, "document.visibilityState"), "ownerless view hides on dismiss")
                } finally {
                    onMain { wv.destroy() }
                }
            }
        }
    }

    @Test
    fun `closing a leftover window after dialog dismiss does not cancel the next dialog show`() {
        val html = "<!-- https://challenges.cloudflare.com/turnstile/v0/api.js --><p>leftover</p>"
        Site { ex ->
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            "<html><body>ok</body></html>".toByteArray()
        }.use { site ->
            withBridge(allowPresent = true) { _ ->
                val state = WebViewCallState(interactive = true)
                val loaded = CountDownLatch(1)
                val wv = onMain {
                    val prev = WebViewCallContext.swap(state)
                    try {
                        WebView(null).apply {
                            setWebViewClient(object : WebViewClient() { override fun onPageFinished(v: WebView, u: String) { loaded.countDown() } })
                            loadDataWithBaseURL("${site.url}/", html, "text/html", "UTF-8", null)
                        }
                    } finally {
                        WebViewCallContext.swap(prev)
                    }
                }
                try {
                    assertTrue(loaded.await(15, TimeUnit.SECONDS))
                    val viewId = WebView::class.java.getDeclaredField("id").apply { isAccessible = true }.getInt(wv)

                    // First dialog shows, then dismisses while the window remains open (owned Turnstile view).
                    onMain {
                        val d1 = Dialog(null).apply { setContentView(wv) }
                        d1.show()
                        d1.dismiss()
                    }
                    // User closes the leftover window -> bridge emits presentClosed while presented map is empty.
                    WebViews.onEvent(buildJsonObject { put("wvEvent", "presentClosed"); put("view", viewId) })

                    // Next Dialog.show() on the same view must NOT be cancelled.
                    val cancelled = AtomicBoolean(false)
                    val d2 = onMain {
                        Dialog(null).apply {
                            setContentView(wv)
                            setOnCancelListener { cancelled.set(true) }
                            show()
                        }
                    }
                    onMain {} // drain main Looper so any posted dialog.cancel() would have executed
                    assertFalse(cancelled.get(), "closing a leftover window after dialog dismiss must not cancel next Dialog.show")
                    assertTrue(d2.isShowing, "second dialog must remain showing")
                } finally {
                    state.ended = true
                    onMain { wv.destroy() }
                }
            }
        }
    }

    @Test
    fun `live turnstile test sitekeys present interactively and return token`() {
        Assumptions.assumeTrue(
            System.getenv("MIHARCHY_LIVE_TURNSTILE") == "1",
            "live Cloudflare Turnstile test skipped unless MIHARCHY_LIVE_TURNSTILE=1",
        )
        fun turnstileHtml(sitekey: String) = """
            <!DOCTYPE html>
            <html>
            <head><meta name="viewport" content="width=device-width, initial-scale=1"></head>
            <body>
            <div id="challenge"></div>
            <script>
              function onTurnstileLoad() {
                turnstile.render('#challenge', {
                  sitekey: '$sitekey',
                  theme: 'dark',
                  appearance: 'interaction-only',
                  callback: function(token) { window.turnstileBridge.postMessage('token:' + token); },
                  'before-interactive-callback': function() { window.turnstileBridge.postMessage('show'); },
                  'after-interactive-callback': function() { window.turnstileBridge.postMessage('hide'); },
                  'error-callback': function(e) { window.turnstileBridge.postMessage('error:' + String(e)); }
                });
              }
            </script>
            <script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit&onload=onTurnstileLoad"></script>
            </body>
            </html>
        """.trimIndent()

        val comixAndroidUa = "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 Mobile Safari/537.36"

        Site { ex ->
            ex.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
            "<html><body>ok</body></html>".toByteArray()
        }.use { site ->
            withBridge(allowPresent = true) { bridge ->
                // 3x..FF forces interactive challenge: window stays presented across dismiss until destroy.
                val state1 = WebViewCallState(interactive = true)
                val shown = CompletableFuture<Unit>()
                val dialogRef = AtomicReference<Dialog>()
                val wvInteractive = onMain {
                    val prev = WebViewCallContext.swap(state1)
                    try {
                        val wv = WebView(null)
                        wv.getSettings().userAgentString = comixAndroidUa
                        addListener(wv, "turnstileBridge", arrayOf(site.url)) { data, _ ->
                            if (data == "show") {
                                val d = Dialog(null).apply { setContentView(wv) }
                                dialogRef.set(d)
                                d.show()
                                shown.complete(Unit)
                            }
                        }
                        wv.loadDataWithBaseURL("${site.url}/", turnstileHtml("3x00000000000000000000FF"), "text/html", "UTF-8", null)
                        wv
                    } finally {
                        WebViewCallContext.swap(prev)
                    }
                }
                try {
                    shown.get(20, TimeUnit.SECONDS)
                    assertTrue(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean)
                    onMain { dialogRef.get()?.dismiss() }
                    Thread.sleep(200)
                    assertTrue(bridge.status.value.jsonObject["presenting"]!!.jsonPrimitive.boolean)
                } finally {
                    state1.ended = true
                    onMain { wvInteractive.destroy() }
                }

                // 1x..AA always-pass test sitekey returns a token.
                val state2 = WebViewCallState(interactive = true)
                val tokenFuture = CompletableFuture<String>()
                val wvPass = onMain {
                    val prev = WebViewCallContext.swap(state2)
                    try {
                        WebView(null).apply {
                            getSettings().userAgentString = comixAndroidUa
                            addListener(this, "turnstileBridge", arrayOf(site.url)) { data, _ ->
                                if (data.startsWith("token:")) tokenFuture.complete(data.removePrefix("token:"))
                                else if (data.startsWith("error:")) tokenFuture.completeExceptionally(AssertionError("unexpected Turnstile error: $data"))
                            }
                            loadDataWithBaseURL("${site.url}/", turnstileHtml("1x00000000000000000000AA"), "text/html", "UTF-8", null)
                        }
                    } finally {
                        WebViewCallContext.swap(prev)
                    }
                }
                try {
                    val token = tokenFuture.get(20, TimeUnit.SECONDS)
                    assertTrue(token.isNotBlank(), "1x..AA must return a Turnstile token: '$token'")
                } finally {
                    state2.ended = true
                    onMain { wvPass.destroy() }
                }
            }
        }
    }

    @Test
    fun `old v1_4_0 helper fails --bridge --check and falls back to WebViewUnavailableException`() {
        // Always runs, even if native/webview isn't built.
        val dir = Files.createTempDirectory("wv-old-helper")
        val oldBin = dir.resolve("miharchy-webview")
        Files.writeString(
            oldBin,
            "#!/bin/sh\necho 'usage: miharchy-webview <http(s) url>' >&2\nexit 2\n",
        )
        Files.setPosixFilePermissions(oldBin, PosixFilePermissions.fromString("rwxr-xr-x"))
        assertFalse(supportsBridge(oldBin), "old v1.4.0 helper must fail --bridge --check")

        val bridge = WebViewBridge(binary = oldBin, profileDir = dir.resolve("profile"), platform = "offscreen")
        val prev = Protocol.bridge
        try {
            Protocol.bridge = bridge::send
            try {
                WebView(null)
                fail("old v1.4.0 helper must throw WebViewUnavailableException instead of hanging")
            } catch (e: WebViewUnavailableException) {
                assertEquals("This source needs a WebView, which Miharchy does not have.", e.message)
            }
        } finally {
            Protocol.bridge = prev
            bridge.shutdown()
            dir.toFile().deleteRecursively()
        }
    }

    @Test
    fun `missing binary falls back to WebViewUnavailableException without crashing`() {
        // Always runs, even if miharchy-webview is not built.
        val missing = Path.of("/tmp/miharchy-webview-definitely-missing-${System.nanoTime()}")
        val profile = Files.createTempDirectory("wv-missing-test")
        val bridge = WebViewBridge(binary = missing, profileDir = profile, platform = "offscreen")
        val prev = Protocol.bridge
        try {
            Protocol.bridge = null
            try {
                WebView(null)
                fail("expected WebViewUnavailableException when no bridge attached")
            } catch (_: WebViewUnavailableException) {
            }

            Protocol.bridge = bridge::send
            try {
                WebView(null)
                fail("expected WebViewUnavailableException when binary is missing")
            } catch (e: WebViewUnavailableException) {
                assertEquals("This source needs a WebView, which Miharchy does not have.", e.message)
            }
            WebViews.cookiesStored("https://example.test/", listOf("a=b"))
        } finally {
            Protocol.bridge = prev
            bridge.shutdown()
            profile.toFile().deleteRecursively()
        }
    }
}
