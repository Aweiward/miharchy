// Ported from mihonapp/mihon@f8e30a86086020aaee1e89a9d015373b1a4ff026
// app/src/main/java/eu/kanade/tachiyomi/data/track/komga/Komga.kt, KomgaApi.kt and KomgaModels.kt
// Licensed under Apache-2.0. Changes: one file, with only the fields read; English status names; every request goes
// through the Komga source that serves the address, with its client and headers, so the source's own login (its
// username and password or API key) is the tracker's, where Mihon leaned on a shared cookie jar; search says why it
// has nothing instead of TODO().

package eu.kanade.tachiyomi.data.track.komga

import eu.kanade.tachiyomi.data.track.BaseTracker
import eu.kanade.tachiyomi.data.track.EnhancedTracker
import eu.kanade.tachiyomi.data.track.TrackerPrefs
import eu.kanade.tachiyomi.data.track.model.Track
import eu.kanade.tachiyomi.data.track.model.TrackSearch
import eu.kanade.tachiyomi.network.GET
import eu.kanade.tachiyomi.network.PUT
import eu.kanade.tachiyomi.network.awaitSuccess
import eu.kanade.tachiyomi.network.jsonMime
import eu.kanade.tachiyomi.network.parseAs
import eu.kanade.tachiyomi.network.trackJson
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.serialization.Serializable
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody

private const val READLIST_API = "/api/v1/readlists"

class Komga(client: OkHttpClient, prefs: TrackerPrefs, private val sources: () -> Collection<Source>) :
    BaseTracker(6L, "Komga", client, prefs),
    EnhancedTracker {

    companion object {
        const val UNREAD = 1L
        const val READING = 2L
        const val COMPLETED = 3L
    }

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
        throw UnsupportedOperationException("Komga finds a manga from its source by itself.")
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

    override fun getAcceptedSources() = listOf("eu.kanade.tachiyomi.extension.all.komga.Komga")

    override suspend fun match(url: String): TrackSearch = getTrackSearch(url)

    /** The Komga source whose server holds [url]: the longest address that does, so a server under another's path wins. */
    private fun source(url: String): HttpSource =
        sources().filterIsInstance<HttpSource>().filter(::accept)
            .mapNotNull { s -> runCatching { s.baseUrl }.getOrNull()?.trimEnd('/')?.takeIf { it.isNotEmpty() && url.startsWith("$it/") }?.let { s to it.length } }
            .maxByOrNull { it.second }?.first
            ?: throw IllegalStateException("No Komga source is set up for this manga's server. Check the address in the source's settings.")

    private suspend fun getTrackSearch(url: String): TrackSearch {
        val source = source(url)
        val track = if (url.contains(READLIST_API)) {
            TrackSearch.create(id).apply { title = source.client.newCall(GET(url, source.headers)).awaitSuccess().parseAs<ReadListDto>().name }
        } else {
            val series = source.client.newCall(GET(url, source.headers)).awaitSuccess().parseAs<SeriesDto>()
            TrackSearch.create(id).apply {
                title = series.metadata.title
                summary = series.metadata.summary
                publishing_status = series.metadata.status
            }
        }

        val progress = source.client
            .newCall(GET("${url.replace("/api/v1/series/", "/api/v2/series/")}/read-progress/tachiyomi", source.headers))
            .awaitSuccess().let {
                if (url.contains("/api/v1/series/")) it.parseAs<ReadProgressV2Dto>() else it.parseAs<ReadProgressDto>().toV2()
            }

        return track.apply {
            cover_url = "$url/thumbnail"
            tracking_url = url
            total_chapters = progress.maxNumberSort.toLong()
            status = when (progress.booksCount) {
                progress.booksUnreadCount -> UNREAD
                progress.booksReadCount -> COMPLETED
                else -> READING
            }
            last_chapter_read = progress.lastReadContinuousNumberSort
        }
    }

    private suspend fun updateProgress(track: Track): Track {
        val source = source(track.tracking_url)
        val payload = if (track.tracking_url.contains("/api/v1/series/")) {
            trackJson.encodeToString(ReadProgressUpdateV2Dto(track.last_chapter_read))
        } else {
            trackJson.encodeToString(ReadProgressUpdateDto(track.last_chapter_read.toInt()))
        }
        source.client.newCall(
            PUT(
                "${track.tracking_url.replace("/api/v1/series/", "/api/v2/series/")}/read-progress/tachiyomi",
                source.headers,
                payload.toRequestBody(jsonMime),
            ),
        ).awaitSuccess().close()
        return getTrackSearch(track.tracking_url)
    }
}

@Serializable
private data class SeriesDto(val metadata: SeriesMetadataDto)

@Serializable
private data class SeriesMetadataDto(val status: String = "", val title: String, val summary: String = "")

@Serializable
private data class ReadListDto(val name: String)

@Serializable
private data class ReadProgressUpdateDto(val lastBookRead: Int)

@Serializable
private data class ReadProgressUpdateV2Dto(val lastBookNumberSortRead: Double)

@Serializable
private data class ReadProgressDto(
    val booksCount: Int,
    val booksReadCount: Int,
    val booksUnreadCount: Int,
    val booksInProgressCount: Int,
    val lastReadContinuousIndex: Int,
) {
    fun toV2() = ReadProgressV2Dto(
        booksCount,
        booksReadCount,
        booksUnreadCount,
        booksInProgressCount,
        lastReadContinuousIndex.toDouble(),
        booksCount.toFloat(),
    )
}

@Serializable
private data class ReadProgressV2Dto(
    val booksCount: Int,
    val booksReadCount: Int,
    val booksUnreadCount: Int,
    val booksInProgressCount: Int,
    val lastReadContinuousNumberSort: Double,
    val maxNumberSort: Float,
)
