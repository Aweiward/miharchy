package eu.kanade.tachiyomi.network

import okhttp3.HttpUrl.Companion.toHttpUrl
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import java.io.File
import java.nio.file.Files

/** A WebView login's live cookies replace the site's stored ones, so signing out there signs core out too. */
class HostCookieJarTest {
    private val file = File(Files.createTempDirectory("jar").toFile(), "cookies.txt")
    private val site = "https://site.test/".toHttpUrl()
    private val other = "https://other.test/".toHttpUrl()
    private val later = "Expires=Wed, 01 Jan 2200 00:00:00 GMT"

    private fun HostCookieJar.names(url: okhttp3.HttpUrl) = loadForRequest(url).map { it.name }.toSet()

    private fun stored(): HostCookieJar = HostCookieJar(file).apply {
        add(site, listOf("login=1; $later", "sess=2", "pref=3; Domain=site.test; $later"))
        add("https://auth.site.test/".toHttpUrl(), listOf("sso=4; $later"))
        add(other, listOf("keep=5; $later", "tmp=6"))
    }

    @Test
    fun aCookieTheWebViewDroppedLeavesMemoryAndTheFile() {
        val jar = stored()
        jar.replace("site.test", listOf(site to "pref=3; Domain=site.test; $later"))
        assertEquals(setOf("pref"), jar.names(site))
        assertEquals(setOf("pref"), jar.names("https://auth.site.test/".toHttpUrl()), "sso left; pref is a domain cookie")
        assertEquals(setOf("pref"), HostCookieJar(file).names(site), "the file lost login too")
    }

    @Test
    fun anEmptyExportClearsTheSite() {
        val jar = stored()
        jar.replace("site.test", emptyList())
        assertEquals(emptySet<String>(), jar.names(site))
        assertEquals(emptySet<String>(), jar.names("https://auth.site.test/".toHttpUrl()))
        assertEquals(emptySet<String>(), HostCookieJar(file).names(site))
    }

    @Test
    fun otherSitesKeepTheirCookies() {
        val jar = stored()
        jar.replace("site.test", listOf(site to "login=new; $later"))
        assertEquals(setOf("login"), jar.names(site))
        assertEquals("new", jar.loadForRequest(site).single().value)
        assertEquals(setOf("keep", "tmp"), jar.names(other))
        assertEquals(setOf("keep"), HostCookieJar(file).names(other), "only persistent cookies reach the file")
        // A lookalike domain is not a subdomain of the site.
        jar.add("https://notsite.test/".toHttpUrl(), listOf("x=1; $later"))
        jar.replace("site.test", emptyList())
        assertEquals(setOf("x"), jar.names("https://notsite.test/".toHttpUrl()))
    }
}
