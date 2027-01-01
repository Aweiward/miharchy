package yomi.host

import android.os.Handler
import android.os.Looper
import android.webkit.ConsoleMessage
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.ValueCallback
import android.webkit.WebView
import eu.kanade.tachiyomi.network.NetworkHelper
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ThreadContextElement
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonObjectBuilder
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import uy.kohesive.injekt.Injekt
import uy.kohesive.injekt.api.get
import java.io.PrintStream
import java.lang.reflect.InvocationHandler
import java.lang.reflect.Method
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import kotlin.coroutines.CoroutineContext

/** Replies and the host's own requests to the app share stdout, one line at a time. */
object Protocol {
    lateinit var out: PrintStream
    /** Optional in-process WebView bridge transport (e.g. miharchy-core's lazy miharchy-webview helper). */
    @Volatile var bridge: ((String) -> Unit)? = null
    private val lock = Any()
    // miharchy-core runs the host in-process with no app to show a WebView unless a bridge is attached.
    val attached get() = ::out.isInitialized || bridge != null
    fun send(line: String) {
        synchronized(lock) {
            val b = bridge
            if (b != null) {
                b(line)
                return
            }
            if (!::out.isInitialized) throw WebViewUnavailableException()
            out.println(line)
        }
    }
}

/** miharchy-core: the source needs a WebView, and none is available. An IOException, so OkHttp passes it on. */
class WebViewUnavailableException : java.io.IOException("This source needs a WebView, which Miharchy does not have.")

/** The source asked to show a human check (e.g. Turnstile) during unattended background work. */
class WebViewInteractionRequiredException(
    message: String = "This source needs a human verification check, which cannot open in the background.",
) : java.io.IOException(message)

/** Per-request call state threaded across coroutines, OkHttp threads, and Handler/Looper to WebView construction. */
class WebViewCallState(val interactive: Boolean) {
    @Volatile var presentRejected: Boolean = false
    @Volatile var rejection: WebViewInteractionRequiredException? = null
    @Volatile var ended: Boolean = false
    val rejected = CompletableDeferred<WebViewInteractionRequiredException>()
    val ownedViews: MutableSet<Int> = ConcurrentHashMap.newKeySet()

    fun reject(error: WebViewInteractionRequiredException = WebViewInteractionRequiredException()) {
        presentRejected = true
        if (rejection == null) rejection = error
        rejected.complete(error)
    }
}

/** Carries whether the current host call is interactive or background across Dispatchers.Main, OkHttp, and Handler.post. */
object WebViewCallContext {
    private val current = ThreadLocal<WebViewCallState?>()
    private val backgroundInFlight = AtomicInteger()
    private val interactiveInFlight = AtomicInteger()

    @JvmStatic
    fun capture(): WebViewCallState? = current.get()

    @JvmStatic
    fun swap(state: WebViewCallState?): WebViewCallState? {
        val prev = current.get()
        if (state == null) current.remove() else current.set(state)
        return prev
    }

    fun currentState(): WebViewCallState? = current.get()

    fun isInteractive(): Boolean {
        current.get()?.let { return it.interactive }
        // Background-safe fallback: if any background call is running and thread context wasn't carried, never pop a window.
        return backgroundInFlight.get() == 0
    }

    fun enter(background: Boolean) {
        if (background) backgroundInFlight.incrementAndGet() else interactiveInFlight.incrementAndGet()
    }

    fun exit(background: Boolean) {
        if (background) backgroundInFlight.decrementAndGet() else interactiveInFlight.decrementAndGet()
    }
}

/** Coroutine context element that propagates [WebViewCallState] across dispatcher switches (e.g. Dispatchers.Main). */
class WebViewContextElement(private val state: WebViewCallState) : ThreadContextElement<WebViewCallState?> {
    companion object Key : CoroutineContext.Key<WebViewContextElement>
    override val key: CoroutineContext.Key<*> get() = Key
    override fun updateThreadContext(context: CoroutineContext): WebViewCallState? = WebViewCallContext.swap(state)
    override fun restoreThreadContext(context: CoroutineContext, oldState: WebViewCallState?) { WebViewCallContext.swap(oldState) }
}

/** Relays Android WebViews to the app's hidden WebKit/Qt WebEngine views. Events run on the main Looper, like Android's callbacks. */
object WebViews {
    private class EvalCallback(val viewId: Int, val cb: ValueCallback<String>)

    private val views = ConcurrentHashMap<Int, WebView>()
    private val nextId = AtomicInteger(1)
    private val callbacks = ConcurrentHashMap<Long, EvalCallback>()
    private val nextCallback = AtomicLong(1)
    private val main by lazy { Handler(Looper.getMainLooper()) }
    private val javaBridge = Executors.newCachedThreadPool { Thread(it, "JavaBridge").apply { isDaemon = true } }

    private val presented = ConcurrentHashMap<Int, android.app.Dialog>()
    private val viewOwners = ConcurrentHashMap<Int, WebViewCallState>()

    /** Shows [view] before a Turnstile challenge loads so it boots visible at desktop size instead of 0x0 hidden. */
    fun prePresent(view: WebView) {
        val state = view.callState
        if (!view.interactive || view.destroyed || view.presentClosedEarly || state == null || state.ended) return
        send("present", view.id) {}
    }

    /** Shows [view] to the user. In background calls, rejects immediately and cancels [dialog] without opening a window. */
    fun present(view: WebView, dialog: android.app.Dialog) {
        if (!view.interactive) {
            view.callState?.reject()
            main.post { dialog.cancel() }
            return
        }
        if (view.presentClosedEarly) {
            main.post { dialog.cancel() }
            return
        }
        view.dialogShown = true
        presented[view.id] = dialog
        send("present", view.id) {}
    }

    fun dismissed(dialog: android.app.Dialog) {
        val id = presented.entries.firstOrNull { it.value === dialog }?.key ?: return
        presented.remove(id)
        val hide = views[id]?.callState == null
        if (Protocol.attached) runCatching { send("unpresent", id) { put("hide", hide) } }
    }

    /** Cookies the host stored go to WebKit too, since on Android the WebView and app share one store. */
    fun cookiesStored(url: String, setCookies: List<String>) {
        if (!Protocol.attached || NetworkHelper.unkept.get() > 0 || setCookies.isEmpty()) return
        runCatching {
            send("cookies", 0) {
                put("url", url)
                put("cookies", json(setCookies))
            }
        }
    }

    fun register(view: WebView): Int = nextId.getAndIncrement().also { views[it] = view }
    fun registerOwner(viewId: Int, state: WebViewCallState?) {
        if (state == null) return
        viewOwners[viewId] = state
        state.ownedViews.add(viewId)
    }
    fun isCallEnded(viewId: Int): Boolean = viewOwners[viewId]?.ended == true
    fun unregister(view: WebView) {
        views.remove(view.id)
        presented.remove(view.id)
        viewOwners.remove(view.id)?.ownedViews?.remove(view.id)
        callbacks.entries.removeIf { it.value.viewId == view.id }
    }
    /** Marks a leaked view from an ended call as destroyed and cleans up host-side state without re-sending destroy. */
    fun reclaimLeaked(viewId: Int) {
        val v = views.remove(viewId)
        v?.destroyed = true
        viewOwners.remove(viewId)?.ownedViews?.remove(viewId)
        val dialog = presented.remove(viewId)
        val failed = mutableListOf<ValueCallback<String>>()
        val it = callbacks.entries.iterator()
        while (it.hasNext()) {
            val e = it.next()
            if (e.value.viewId == viewId && callbacks.remove(e.key, e.value)) failed += e.value.cb
        }
        if (failed.isNotEmpty() || dialog != null) {
            main.post {
                failed.forEach { cb -> runCatching { cb.onReceiveValue("null") } }
                dialog?.let { d -> runCatching { d.cancel() } }
            }
        }
    }
    /** Destroys any views still open under [state] (e.g. after fast rejection or cancellation). */
    fun destroyOwned(state: WebViewCallState) {
        main.post {
            state.ownedViews.toList().forEach { id ->
                views[id]?.let { v -> if (!v.destroyed) runCatching { v.destroy() } }
            }
        }
    }
    fun callback(viewId: Int, cb: ValueCallback<String>): Long = nextCallback.getAndIncrement().also { callbacks[it] = EvalCallback(viewId, cb) }

    fun cssWidth(v: WebView): Int = sizeOr(v.width, v.resources.displayMetrics.widthPixels, v)
    fun cssHeight(v: WebView): Int = sizeOr(v.height, v.resources.displayMetrics.heightPixels, v)
    private fun sizeOr(px: Int, fallback: Int, v: WebView) = ((if (px > 0) px else fallback) / v.resources.displayMetrics.density).toInt()

    fun json(map: Map<String, String>) = JsonObject(map.mapValues { JsonPrimitive(it.value) })
    fun json(list: List<String>) = JsonArray(list.map(::JsonPrimitive))

    fun send(op: String, view: Int, fields: JsonObjectBuilder.() -> Unit) {
        // miharchy-core: a view that cannot be shown must not stay registered, or later cookie syncs would fail too.
        if (!Protocol.attached) {
            views.remove(view)
            throw WebViewUnavailableException()
        }
        try {
            Protocol.send(buildJsonObject { put("wv", op); put("view", view); fields() }.toString())
        } catch (e: Throwable) {
            if (op == "create") views.remove(view)
            throw e
        }
    }

    /** Fails pending eval callbacks for [viewId] and synthesizes presentClosed + gone. */
    private fun failView(viewId: Int, crashed: Boolean) {
        val failed = mutableListOf<ValueCallback<String>>()
        val it = callbacks.entries.iterator()
        while (it.hasNext()) {
            val e = it.next()
            if (e.value.viewId == viewId && callbacks.remove(e.key, e.value)) failed += e.value.cb
        }
        val dialog = presented.remove(viewId)
        val view = views[viewId]
        main.post {
            failed.forEach { cb -> runCatching { cb.onReceiveValue("null") } }
            dialog?.let { d -> runCatching { d.cancel() } }
            if (view != null && !view.destroyed) {
                runCatching {
                    view.getWebViewClient().onRenderProcessGone(view, object : RenderProcessGoneDetail() {
                        override fun didCrash() = crashed
                        override fun rendererPriorityAtExit() = 0
                    })
                }
            }
        }
    }

    /** Called by the bridge supervisor when the helper process dies mid-call: fails pending evals and synthesizes gone/presentClosed. */
    fun onBridgeCrash(viewIds: Collection<Int>) {
        val ids = LinkedHashSet(viewIds)
        callbacks.values.forEach { ids += it.viewId }
        ids.forEach { failView(it, crashed = true) }
    }

    fun onEvent(msg: JsonObject) {
        val viewId = msg["view"]?.jsonPrimitive?.intOrNull ?: -1
        val view = views[viewId]
        fun s(k: String) = msg[k]?.jsonPrimitive?.contentOrNull.orEmpty()
        when (s("wvEvent")) {
            "eval" -> {
                val cbId = msg["cb"]?.jsonPrimitive?.content?.toLongOrNull() ?: return
                val entry = callbacks[cbId] ?: return
                if (entry.viewId != viewId) return
                if (!callbacks.remove(cbId, entry)) return
                main.post { entry.cb.onReceiveValue(s("value").ifEmpty { "null" }) }
            }
            "pageStarted" -> view?.let { v -> main.post { if (!v.destroyed) v.onPageStarted(s("url")) } }
            "pageFinished" -> view?.let { v -> main.post { if (!v.destroyed) v.onPageFinished(s("url")) } }
            "console" -> view?.let { v ->
                val level = runCatching { ConsoleMessage.MessageLevel.valueOf(s("level").uppercase()) }.getOrDefault(ConsoleMessage.MessageLevel.LOG)
                main.post { v.onConsole(ConsoleMessage(s("message"), s("source"), msg["line"]?.jsonPrimitive?.intOrNull ?: 0, level)) }
            }
            // A request the page made. Extensions watch these through shouldInterceptRequest.
            "request" -> view?.let { v ->
                val url = s("url")
                val method = s("method").ifEmpty { "GET" }
                val isMain = msg["main"]?.jsonPrimitive?.booleanOrNull ?: false
                val reqHeaders = (msg["headers"] as? JsonObject)
                    ?.mapValues { it.value.jsonPrimitive.contentOrNull.orEmpty() }
                    ?: emptyMap()
                javaBridge.execute {
                    if (v.destroyed) return@execute
                    val request = object : android.webkit.WebResourceRequest {
                        override fun getUrl() = android.net.Uri.parse(url)
                        override fun isForMainFrame() = isMain
                        override fun isRedirect() = false
                        override fun hasGesture() = false
                        override fun getMethod() = method
                        override fun getRequestHeaders(): Map<String, String> = reqHeaders
                    }
                    val response = runCatching { v.getWebViewClient().shouldInterceptRequest(v, request) }
                        .onFailure { System.err.println("shouldInterceptRequest: $it") }
                        .getOrNull()
                    // Only fetch() waits for an answer. Tell it to go ahead or use this response.
                    val id = msg["id"]?.jsonPrimitive?.content ?: return@execute
                    if (v.destroyed) return@execute
                    // Offered to every frame, but only the one that asked has this id.
                    val script = "(function deliver(w) { try { w.__yomiIntercepted && w.__yomiIntercepted(${JsonPrimitive(id)}, ${answer(response)}); } catch (e) {} " +
                        "try { for (let i = 0; i < w.frames.length; i++) deliver(w.frames[i]); } catch (e) {} })(window)"
                    runCatching { send("eval", v.id) { put("script", script) } }
                }
            }
            "call" -> view?.let { v -> javaBridge.execute { callInterface(v, s("name"), s("method"), msg["args"]?.jsonArray.orEmpty()) } }
            "message" -> view?.let { v -> main.post { postMessage(v, s("name"), s("data"), s("origin"), msg["main"]?.jsonPrimitive?.booleanOrNull ?: true) } }
            "presentClosed" -> {
                val dialog = presented.remove(viewId)
                if (dialog != null) main.post { dialog.cancel() }
                else views[viewId]?.let { v -> if (!v.dialogShown) v.presentClosedEarly = true }
            }
            "gone" -> failView(viewId, msg["crashed"]?.jsonPrimitive?.booleanOrNull ?: true)
            "cookie" -> handleCookieEvent(msg)
        }
    }

    /** Collects every unexpired cookie in [HostCookieJar], grouped by origin URL for seeding a newly spawned bridge. */
    fun seedCookies(): Map<String, List<String>> {
        val jar = runCatching { Injekt.get<NetworkHelper>().cookieJar }.getOrNull() ?: return emptyMap()
        return jar.allCookies().groupBy(
            keySelector = { c ->
                val host = if (':' in c.domain) "[${c.domain}]" else c.domain
                "${if (c.secure) "https" else "http"}://$host${c.path}"
            },
            valueTransform = { it.toString() },
        )
    }

    /** Applies a cookie added inside the WebView back into HostCookieJar without echoing it back to the WebView. */
    private fun handleCookieEvent(msg: JsonObject) {
        if (msg["action"]?.jsonPrimitive?.contentOrNull != "add") return
        val name = msg["name"]?.jsonPrimitive?.contentOrNull ?: return
        val value = msg["value"]?.jsonPrimitive?.contentOrNull ?: return
        val rawDomain = msg["domain"]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotBlank() } ?: return
        val domain = rawDomain.trimStart('.').lowercase()
        val path = msg["path"]?.jsonPrimitive?.contentOrNull?.takeIf { it.startsWith("/") } ?: "/"
        val cookie = runCatching {
            val b = okhttp3.Cookie.Builder().name(name).value(value).path(path)
            if (rawDomain.startsWith(".")) b.domain(domain) else b.hostOnlyDomain(domain)
            (msg["expires"] as? JsonPrimitive)?.doubleOrNull?.let { b.expiresAt(it.toLong()) }
            if (msg["secure"]?.jsonPrimitive?.booleanOrNull == true) b.secure()
            if (msg["httpOnly"]?.jsonPrimitive?.booleanOrNull == true) b.httpOnly()
            b.build()
        }.getOrNull() ?: return
        runCatching { Injekt.get<NetworkHelper>().cookieJar.saveFromWebView(cookie) }
    }

    /** null lets the fetch go ahead. Otherwise it's the response, with the body in base64. */
    private fun answer(r: android.webkit.WebResourceResponse?): String {
        if (r == null) return "null"
        val data = r.data ?: return """{"error":true}"""
        val body = runCatching { data.use { it.readBytes() } }.getOrDefault(ByteArray(0))
        return buildJsonObject {
            put("status", r.statusCode)
            put("reason", r.reasonPhrase ?: "OK")
            put("headers", json((r.responseHeaders ?: emptyMap()) + listOfNotNull(r.mimeType?.let { "Content-Type" to it }).toMap()))
            put("body", java.util.Base64.getEncoder().encodeToString(body))
        }.toString()
    }

    /** A page called `window.<name>.<method>(...)` on an object added with addJavascriptInterface. */
    private fun callInterface(view: WebView, name: String, method: String, args: List<JsonElement>) {
        val target = view.interfaces[name] ?: return
        val m = target.javaClass.methods.firstOrNull {
            it.name == method && it.parameterCount == args.size && it.isAnnotationPresent(JavascriptInterface::class.java)
        } ?: return
        try {
            m.isAccessible = true
            m.invoke(target, *m.parameterTypes.zip(args).map { (type, arg) -> convert(type, arg) }.toTypedArray())
        } catch (e: Throwable) {
            System.err.println("JavaScript interface $name.$method failed: $e")
        }
    }

    private fun convert(type: Class<*>, arg: JsonElement): Any? {
        val p = arg as? JsonPrimitive
        return when (type) {
            String::class.java -> p?.contentOrNull ?: arg.toString()
            Int::class.javaPrimitiveType, Int::class.javaObjectType -> p?.content?.toDoubleOrNull()?.toInt() ?: 0
            Long::class.javaPrimitiveType, Long::class.javaObjectType -> p?.content?.toDoubleOrNull()?.toLong() ?: 0L
            Double::class.javaPrimitiveType, Double::class.javaObjectType -> p?.content?.toDoubleOrNull() ?: 0.0
            Float::class.javaPrimitiveType, Float::class.javaObjectType -> p?.content?.toFloatOrNull() ?: 0f
            Boolean::class.javaPrimitiveType, Boolean::class.javaObjectType -> p?.booleanOrNull ?: false
            else -> null
        }
    }

    /** A page posted to a web message listener. Hand it over like Chromium does. */
    private fun postMessage(view: WebView, name: String, data: String, origin: String, isMainFrame: Boolean) {
        if (view.destroyed) return
        val (rules, handler) = view.listeners[name] ?: return
        if (!rules.any { originMatches(it, origin) }) return
        val payload = InvocationHandler { _, m, _ ->
            when (m.name) {
                "getType" -> 0
                "getAsString" -> data
                "getAsArrayBuffer" -> data.toByteArray()
                else -> null
            }
        }
        val message = InvocationHandler { _, m, _ ->
            when (m.name) {
                "getMessagePayload" -> payload
                "getData" -> data
                "getPorts" -> emptyArray<InvocationHandler>()
                else -> null
            }
        }
        val reply = InvocationHandler { _, m, args ->
            if (m.name == "postMessage") {
                val text = args?.getOrNull(0) as? String ?: return@InvocationHandler null
                runCatching {
                    send("eval", view.id) {
                        put("script", "(() => { const o = window[${JsonPrimitive(name)}]; o && typeof o.onmessage === 'function' && o.onmessage({ data: ${JsonPrimitive(text)} }); })()")
                    }
                }
            }
            null
        }
        try {
            handler.invoke(null, ON_POST_MESSAGE, arrayOf(view, message, android.net.Uri.parse(origin), isMainFrame, reply))
        } catch (e: Throwable) {
            System.err.println("web message listener $name failed: $e")
            e.printStackTrace()
        }
    }

    // Chromium's origin rules: "*", an origin, or a wildcard host like https://*.example.com.
    fun originMatches(rule: String, origin: String): Boolean {
        if (rule == "*") return true
        if (!rule.contains("*.")) return rule.trimEnd('/') == origin
        val (scheme, host) = rule.split("://", limit = 2).let { it[0] to it.getOrElse(1) { "" }.removePrefix("*.") }
        val o = origin.split("://", limit = 2)
        return o.size == 2 && o[0] == scheme && (o[1] == host || o[1].endsWith(".$host"))
    }

    private interface WebMessageListener {
        fun onPostMessage(view: WebView, message: InvocationHandler, sourceOrigin: android.net.Uri, isMainFrame: Boolean, replyProxy: InvocationHandler)
    }

    private val ON_POST_MESSAGE: Method = WebMessageListener::class.java.methods.first { it.name == "onPostMessage" }
}
