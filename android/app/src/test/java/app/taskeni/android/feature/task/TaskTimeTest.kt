package app.taskeni.android.feature.task

import app.taskeni.android.model.TimeLog
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.Locale

class TaskTimeTest {
    @Test fun formatsLikeTheWeb() {
        assertEquals("0m", TimeText.format(0))
        assertEquals("45m", TimeText.format(45))
        assertEquals("2h", TimeText.format(120))
        assertEquals("1h 30m", TimeText.format(90))
    }

    @Test fun parsesDurations() {
        assertEquals(45, TimeText.parse("45"))
        assertEquals(45, TimeText.parse("45m"))
        assertEquals(90, TimeText.parse("1h 30m"))
        assertEquals(90, TimeText.parse("1.5h"))
        assertEquals(120, TimeText.parse(" 2H "))
        assertEquals(0, TimeText.parse(""))
        assertEquals(0, TimeText.parse("soon"))
        assertEquals(100_000, TimeText.parse("99999999"))
    }

    @Test fun aStoppedTimerLogsAtLeastAMinute() {
        assertEquals(1, TimeText.minutesSince(1_000.0, 2_000))
        assertEquals(5, TimeText.minutesSince(0.0, 5 * 60_000L + 10_000))
        assertEquals("4:05", TimeText.clock(0.0, 245_000))
        assertEquals("1:02:03", TimeText.clock(0.0, 3_723_000))
    }

    @Test fun summary() {
        assertEquals("45m of 2h", TimeText.summary(45, 120))
        assertEquals("1h tracked", TimeText.summary(60, null))
    }

    private val ids = generateSequence(1) { it + 1 }.iterator()
    private fun id(prefix: String) = "${prefix}_${ids.next()}"

    @Test fun stopWritesTheWholeLogListAndAnActivityRow() {
        val existing = listOf(TimeLog("tl_a", "u1", "Priya", 30, 1_000.0, true))
        val ops = TimeOps.stop("t1", existing, "u1", startedAtMs = 0.0, nowMs = 65 * 60_000L, newId = ::id)
        assertEquals(2, ops.size)
        val task = ops[0].toJson().toString()
        assertEquals(
            """{"c":"tasks","id":"t1","op":"put","f":{"timer":null,"timeLogs":[{"id":"tl_a","userId":"u1","minutes":30,"at":1000.0},{"id":"tl_1","userId":"u1","minutes":65,"at":3900000.0}]}}""",
            task,
        )
        assertEquals("""{"c":"activity","id":"a_2","op":"put","f":{"taskId":"t1","text":"logged 1h 5m"}}""", ops[1].toJson().toString())
    }

    @Test fun startEstimateAndRemove() {
        assertEquals("""{"c":"tasks","id":"t1","op":"put","f":{"timer":{"userId":"u1","startedAt":5000.0}}}""", TimeOps.start("t1", "u1", 5_000).toJson().toString())
        val est = TimeOps.estimate("t1", null, ::id)
        assertEquals("""{"c":"tasks","id":"t1","op":"put","f":{"estimate":null}}""", est[0].toJson().toString())
        assertTrue(est[1].toJson().toString().contains("cleared the estimate"))
        val logs = listOf(TimeLog("a", "u1", minutes = 5), TimeLog("b", "u1", minutes = 7))
        val removed = TimeOps.remove("t1", logs, "a", ::id)
        assertEquals("""{"c":"tasks","id":"t1","op":"put","f":{"timeLogs":[{"id":"b","userId":"u1","minutes":7,"at":0.0}]}}""", removed[0].toJson().toString())
    }

    @Test fun reminderPresets() {
        val zone = ZoneId.of("Europe/London")
        val morning = ZonedDateTime.of(2026, 11, 23, 10, 5, 0, 0, zone).toInstant() // a Monday
        val p = ReminderPresets.quick(morning, zone)
        assertEquals(listOf("later", "tomorrow", "monday"), p.map { it.id })
        assertEquals(ZonedDateTime.of(2026, 11, 23, 13, 15, 0, 0, zone).toInstant().toEpochMilli(), p[0].atMillis)
        assertEquals(ZonedDateTime.of(2026, 11, 30, 9, 0, 0, 0, zone).toInstant().toEpochMilli(), p[2].atMillis)
        // Late in the evening there's no "later today".
        val late = ZonedDateTime.of(2026, 11, 23, 22, 0, 0, 0, zone).toInstant()
        assertEquals(listOf("tomorrow", "monday"), ReminderPresets.quick(late, zone).map { it.id })
    }

    @Test fun reminderText() {
        val zone = ZoneId.of("UTC")
        val now = Instant.parse("2026-11-23T10:00:00Z")
        assertEquals("today at 3:15 PM", ReminderText.at(Instant.parse("2026-11-23T15:15:00Z").toEpochMilli(), zone, now, Locale.US).replace(' ', ' '))
        assertEquals("tomorrow at 9:00 AM", ReminderText.at(Instant.parse("2026-11-24T09:00:00Z").toEpochMilli(), zone, now, Locale.US).replace(' ', ' '))
        assertNull(null)
    }
}
