package miharchy.core

import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import kotlin.test.Test
import kotlin.test.assertEquals

class FetchIntervalTest {
    private val zone = ZoneId.of("Europe/Paris")
    private fun day(d: Int) = LocalDate.of(2026, 1, 1).plusDays(d.toLong()).atTime(12, 0).atZone(zone).toInstant().toEpochMilli()

    @Test fun weeklyUploadsGiveSeven() = assertEquals(7, FetchInterval.calculate(listOf(day(0), day(7), day(14), day(21)), emptyList(), zone))

    @Test fun tooFewDatesDefaultToSeven() = assertEquals(7, FetchInterval.calculate(listOf(day(0), day(3), 0), listOf(day(0), day(0), day(0)), zone))

    @Test fun missingUploadsFallBackToFetches() = assertEquals(2, FetchInterval.calculate(listOf(0, 0, 0), listOf(day(0), day(2), day(4)), zone))

    @Test fun clampsToOneAndMax() {
        assertEquals(FetchInterval.MAX_INTERVAL, FetchInterval.calculate(listOf(day(0), day(100), day(200)), emptyList(), zone))
        assertEquals(1, FetchInterval.calculate(listOf(day(0), day(1), day(2)), emptyList(), zone))
    }

    @Test fun windowIsYesterdayToEndOfToday() {
        val now = ZonedDateTime.of(2026, 3, 29, 10, 0, 0, 0, zone) // a DST change day in Paris
        val (lo, hi) = FetchInterval.window(now)
        assertEquals(LocalDate.of(2026, 3, 28).atStartOfDay(zone).toInstant().toEpochMilli(), lo)
        assertEquals(LocalDate.of(2026, 3, 30).atStartOfDay(zone).toInstant().toEpochMilli() - 1, hi)
    }

    @Test fun nextIsLatestPlusIntervalCycles() {
        val now = ZonedDateTime.of(2026, 1, 11, 9, 0, 0, 0, zone)
        val next = FetchInterval.next(0, 0, 7, day(0), now, FetchInterval.window(now))
        assertEquals(LocalDate.of(2026, 1, 15).atStartOfDay(zone).toInstant().toEpochMilli(), next)
    }

    @Test fun customIntervalIsNegative() {
        val now = ZonedDateTime.of(2026, 1, 2, 9, 0, 0, 0, zone)
        val next = FetchInterval.next(0, -3, -3, day(0), now, FetchInterval.window(now))
        assertEquals(LocalDate.of(2026, 1, 4).atStartOfDay(zone).toInstant().toEpochMilli(), next)
    }

    @Test fun aLongQuietMangaBacksOffIntoTheFuture() {
        // 40 days since the last chapter with a 3-day interval: the step doubles to 6, so the next update is day 42, not day 21.
        val now = ZonedDateTime.of(2026, 2, 10, 9, 0, 0, 0, zone)
        val next = FetchInterval.next(0, 0, 3, day(0), now, FetchInterval.window(now))
        assertEquals(LocalDate.of(2026, 2, 12).atStartOfDay(zone).toInstant().toEpochMilli(), next)
    }
}
