package miharchy.core

import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit
import kotlin.math.absoluteValue

/**
 * Mihon's `FetchInterval` (#440): a manga's release period in days, from its chapters' upload dates (or, with too few,
 * the dates core first saw them), and its expected next update. A negative stored interval is the user's own, as in Mihon.
 * All times are epoch ms; days are local dates in [zone].
 */
object FetchInterval {
    const val MAX_INTERVAL = 28
    private const val GRACE_PERIOD = 1L

    /** Start of yesterday to the end of today, ms: a manga whose next update is past the end is not due. */
    fun window(now: ZonedDateTime): Pair<Long, Long> {
        val today = now.toLocalDate().atStartOfDay(now.zone)
        return today.minusDays(GRACE_PERIOD).toEpochSecond() * 1000 to today.plusDays(GRACE_PERIOD).toEpochSecond() * 1000 - 1
    }

    /** [uploads] and [fetches] are each chapter's upload and first-fetch times, ms; an upload of 0 is unknown. */
    fun calculate(uploads: List<Long>, fetches: List<Long>, zone: ZoneId): Int {
        val size = maxOf(uploads.size, fetches.size)
        val take = if (size <= 8) 3 else 10
        fun days(times: List<Long>) = times.filter { it > 0 }.sortedDescending()
            .map { Instant.ofEpochMilli(it).atZone(zone).toLocalDate() }.distinct().take(take)
        fun period(d: List<java.time.LocalDate>) = ChronoUnit.DAYS.between(d.last(), d.first()).floorDiv((d.size - 1).toLong()).toInt()
        val up = days(uploads)
        val fe = days(fetches)
        val interval = when {
            up.size >= 3 -> period(up)
            fe.size >= 3 -> period(fe)
            else -> 7
        }
        return interval.coerceIn(1, MAX_INTERVAL)
    }

    /**
     * The next update, ms. [stored] and [storedInterval] are the manga's current values, [interval] the one to use, and
     * [latest] the last time a chapter appeared (0 when none). A stored next update still in [window] stays.
     */
    fun next(stored: Long, storedInterval: Int, interval: Int, latest: Long, now: ZonedDateTime, window: Pair<Long, Long>): Long {
        if (stored in window.first..window.second + 1 && storedInterval != 0) return stored
        val latestDay = Instant.ofEpochMilli(if (latest > 0) latest else now.toInstant().toEpochMilli()).atZone(now.zone).toLocalDate().atStartOfDay()
        val since = ChronoUnit.DAYS.between(latestDay, now.toLocalDateTime()).toInt()
        val step = if (interval < 0) interval.absoluteValue else increase(interval, since)
        val cycle = since.floorDiv(step)
        // The backed-off step, as Mihon's ReleaseSchedule.nextCheck: the interval would land a long-quiet manga in the past.
        return latestDay.plusDays((cycle + 1L) * step).atZone(now.zone).toEpochSecond() * 1000
    }

    /**
     * Mihon's `toMangaUpdate`: stores manga [id]'s interval and next update, from its chapters. [fetchInterval] stands for
     * the stored interval: negative keeps that custom one, anything else is calculated again.
     */
    fun store(c: java.sql.Connection, id: Long, fetchInterval: Int, now: ZonedDateTime = ZonedDateTime.now()) {
        val stored = c.query("SELECT coalesce(state_chapter_next_update, 0) FROM manga WHERE id = ?", id) { it.getLong(1) }.single()
        val chapters = c.query("SELECT coalesce(remote_date_upload, 0), state_date_fetch FROM chapter WHERE manga_id = ?", id) { it.getLong(1) to it.getLong(2) }
        val interval = if (fetchInterval < 0) fetchInterval else calculate(chapters.map { it.first }, chapters.map { it.second }, now.zone)
        val next = next(stored, fetchInterval, interval, chapters.maxOfOrNull { it.second } ?: 0, now, window(now))
        c.update("UPDATE manga SET state_chapter_fetch_interval = ?, state_chapter_next_update = ? WHERE id = ?", interval, next, id)
    }

    // Mihon doubles the step while more than 10 cycles were missed.
    private fun increase(delta: Int, since: Int): Int =
        if (delta >= MAX_INTERVAL) MAX_INTERVAL else if (since.floorDiv(delta) + 1 > 10) increase(delta * 2, since) else delta
}
