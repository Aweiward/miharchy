// Ported from mihonapp/mihon@f8e30a86086020aaee1e89a9d015373b1a4ff026
// app/src/main/java/eu/kanade/tachiyomi/data/track/kavita/Kavita.kt, KavitaApi.kt, KavitaInterceptor.kt and KavitaModels.kt
// Licensed under Apache-2.0. Changes: one file, with only the fields read; English status names; the server and API key
// come from the settings of whichever Kavita source has the address's API URL, not of three fixed source ids; requests
// go through that source's client; a token is fetched when first needed and again once after a 401, instead of all at
// the first request; the API key is a query parameter OkHttp encodes; search says why it has nothing instead of TODO().

package eu.kanade.tachiyomi.data.track.kavita

import android.app.Application
import android.content.Context
import eu.kanade.tachiyomi.data.track.BaseTracker
import eu.kanade.tachiyomi.data.track.EnhancedTracker
import eu.kanade.tachiyomi.data.track.TrackerPrefs
import eu.kanade.tachiyomi.data.track.model.Track
import eu.kanade.tachiyomi.data.track.model.TrackSearch
import eu.kanade.tachiyomi.network.GET
import eu.kanade.tachiyomi.network.HttpException
import eu.kanade.tachiyomi.network.POST
import eu.kanade.tachiyomi.network.await
import eu.kanade.tachiyomi.network.jsonMime
import eu.kanade.tachiyomi.network.parseAs
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.serialization.Serializable
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import java.util.concurrent.ConcurrentHashMap

class Kavita(client: OkHttpClient, prefs: TrackerPrefs, private val sources: () -> Collection<Source>) :
    BaseTracker(8L, "Kavita", client, prefs),
    EnhancedTracker {

    companion object {
        const val UNREAD = 1L
        const val READING = 2L
        const val COMPLETED = 3L
    }

    /** A Kavita server as a source's settings name it. */
    private class Server(val source: HttpSource, val apiUrl: String, val apiKey: String)

    // JWTs by API URL and key, in memory only, so a changed key fetches a new one.
    private val tokens = ConcurrentHashMap<Pair<String, String>, String>()

    override fun getStatusList(): List<Long> = listOf(UNREAD, READING, COMPLETED)

    override fun getStatus(status: Long): String? = when (status) {
        UNREAD -> "Unread"
        READING -> "Reading"
        COMPLETED -> "Completed"
        else -> null
    }

    override fun getReadingStatus(): Long = READING

    override fun getRereadingStatus(): Long = -1

    override fun getCompletionStatus(): Long = COMPLETED

    override fun getScoreList(): List<String> = listOf()

    override fun displayScore(track: Track): String = ""

    override suspend fun update(track: Track, didReadChapter: Boolean): Track {
        if (track.status != COMPLETED) {
            if (didReadChapter) {
                if (track.last_chapter_read.toLong() == track.total_chapters && track.total_chapters > 0) {
                    track.status = COMPLETED
                } else {
                    track.status = READING
                }
            }
        }
        return updateProgress(track)
    }

    override suspend fun bind(track: Track, hasReadChapters: Boolean): Track {
        return track
    }

    override suspend fun search(query: String): List<TrackSearch> {
        throw UnsupportedOperationException("Kavita finds a manga from its source by itself.")
    }

    override suspend fun refresh(track: Track): Track {
        val remoteTrack = getTrackSearch(track.tracking_url)
        track.copyPersonalFrom(remoteTrack)
        track.total_chapters = remoteTrack.total_chapters
        return track
    }

    override suspend fun login(username: String, password: String) {
        saveCredentials("user", "pass")
    }

    // [Tracker].isLogged works by checking that credentials are saved.
    // By saving dummy, unused credentials, we can activate the tracker simply by login/logout
    override fun loginNoop() {
        saveCredentials("user", "pass")
    }

    override fun getAcceptedSources() = listOf("eu.kanade.tachiyomi.extension.all.kavita.Kavita")

    override suspend fun match(url: String): TrackSearch = getTrackSearch(url)

    private fun getApiFromUrl(url: String): String {
        return url.split("/api/").first() + "/api"
    }

    /* Strips serie id from URL */
    private fun getIdFromUrl(url: String): Int {
        return url.substringAfterLast("/").toInt()
    }

    /** The Kavita source whose API URL setting [url] is on, with that source's API key. */
    private fun server(url: String): Server {
        val api = getApiFromUrl(url)
        for (source in sources().filterIsInstance<HttpSource>().filter(::accept)) {
            val preferences = Application().getSharedPreferences("source_${source.id}", Context.MODE_PRIVATE)
            val apiUrl = preferences.getString("APIURL", "").orEmpty().trimEnd('/')
            val apiKey = preferences.getString("APIKEY", "").orEmpty()
            if (apiUrl == api && apiKey.isNotEmpty()) return Server(source, apiUrl, apiKey)
        }
        throw IllegalStateException("No Kavita source is set up for this manga's server. Set its address and API key in the source's settings.")
    }

    /** A JWT for the server's API key. A refused key is an error that never quotes the key. */
    private suspend fun token(server: Server): String {
        tokens[server.apiUrl to server.apiKey]?.let { return it }
        val url = "${server.apiUrl}/Plugin/authenticate".toHttpUrl().newBuilder()
            .addQueryParameter("apiKey", server.apiKey)
            .addQueryParameter("pluginName", "Tachiyomi-Kavita")
            .build()
        val token = server.source.client.newCall(POST(url.toString(), body = EMPTY_JSON_BODY)).await().use {
            if (it.code == 401) throw IllegalStateException("Kavita did not accept the source's API key.")
            if (!it.isSuccessful) throw HttpException(it.code)
            it.parseAs<AuthenticationDto>().token
        }
        tokens[server.apiUrl to server.apiKey] = token
        return token
    }

    /** [request] with the server's token, fetched again once if the server no longer takes it. */
    private suspend fun call(server: Server, request: Request): Response {
        suspend fun send() = server.source.client.newCall(request.newBuilder().header("Authorization", "Bearer ${token(server)}").build()).await()
        var response = send()
        if (response.code == 401) {
            response.close()
            tokens.remove(server.apiUrl to server.apiKey)
            response = send()
        }
        if (!response.isSuccessful) {
            response.close()
            throw HttpException(response.code)
        }
        return response
    }

    /*
     * Returns total chapters in the series.
     * Ignores volumes.
     * Volumes consisting of 1 file treated as chapter
     */
    private suspend fun getTotalChapters(server: Server, url: String): Long {
        val listVolumeDto = call(server, GET("${getApiFromUrl(url)}/Series/volumes?seriesId=${getIdFromUrl(url)}")).parseAs<List<VolumeDto>>()
        var volumeNumber = 0L
        var maxChapterNumber = 0L
        for (volume in listVolumeDto) {
            val top = volume.chapters.maxOfOrNull { it.number?.toFloatOrNull() ?: 0f } ?: continue
            if (top == 0f) {
                volumeNumber++
            } else if (maxChapterNumber < top) {
                maxChapterNumber = top.toLong()
            }
        }

        return if (maxChapterNumber > volumeNumber) maxChapterNumber else volumeNumber
    }

    private suspend fun getLatestChapterRead(server: Server, url: String): Double {
        call(server, GET("${getApiFromUrl(url)}/Tachiyomi/latest-chapter?seriesId=${getIdFromUrl(url)}")).use {
            if (it.code == 204) return 0.0
            return it.parseAs<ChapterDto>().number?.replace(",", ".")?.toDoubleOrNull() ?: 0.0
        }
    }

    private suspend fun getTrackSearch(url: String): TrackSearch {
        val server = server(url)
        val seriesDto = call(server, GET(url)).parseAs<SeriesDto>()
        return TrackSearch.create(id).apply {
            cover_url = seriesDto.thumbnailUrl.orEmpty()
            tracking_url = url
            total_chapters = getTotalChapters(server, url)
            title = seriesDto.name
            status = when (seriesDto.pagesRead) {
                seriesDto.pages -> COMPLETED
                0 -> UNREAD
                else -> READING
            }
            last_chapter_read = getLatestChapterRead(server, url)
        }
    }

    private suspend fun updateProgress(track: Track): Track {
        val server = server(track.tracking_url)
        val requestUrl = "${getApiFromUrl(track.tracking_url)}/Tachiyomi/mark-chapter-until-as-read?seriesId=${getIdFromUrl(track.tracking_url)}&chapterNumber=${track.last_chapter_read}"
        call(server, POST(requestUrl, body = EMPTY_JSON_BODY)).close()
        return getTrackSearch(track.tracking_url)
    }
}

private val EMPTY_JSON_BODY = "{}".toRequestBody(jsonMime)

@Serializable
private data class SeriesDto(val name: String, val thumbnailUrl: String? = "", val pages: Int, val pagesRead: Int)

@Serializable
private data class VolumeDto(val chapters: List<ChapterDto> = emptyList())

@Serializable
private data class ChapterDto(val number: String? = "-1")

@Serializable
private data class AuthenticationDto(val token: String)
