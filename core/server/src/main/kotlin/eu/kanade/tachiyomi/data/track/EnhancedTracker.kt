// Ported from mihonapp/mihon@f8e30a86086020aaee1e89a9d015373b1a4ff026
// app/src/main/java/eu/kanade/tachiyomi/data/track/EnhancedTracker.kt
// Licensed under Apache-2.0. Changes: match takes the manga's URL and throws instead of answering null, so core can
// say why; isTrackFrom and migrateTrack are left out.

package eu.kanade.tachiyomi.data.track

import eu.kanade.tachiyomi.data.track.model.TrackSearch
import eu.kanade.tachiyomi.source.Source

/**
 * A tracker that will never prompt the user to manually bind an entry.
 * It is expected that such tracker can only work with specific sources and unique IDs.
 */
interface EnhancedTracker {

    /**
     * This tracker will only work with the sources that are accepted by this filter function.
     */
    fun accept(source: Source): Boolean = source::class.qualifiedName in getAcceptedSources()

    /**
     * Fully qualified source classes that this tracker is compatible with.
     */
    fun getAcceptedSources(): List<String>

    /** Turns the tracker on: it has no account of its own, so dummy credentials stand for the login. */
    fun loginNoop()

    /** The entry for a manga of an accepted source, found by the manga's own URL. */
    suspend fun match(url: String): TrackSearch
}
