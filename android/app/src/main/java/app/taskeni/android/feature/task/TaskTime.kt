package app.taskeni.android.feature.task

import app.taskeni.android.data.SyncOp
import app.taskeni.android.model.TimeLog
import app.taskeni.android.session.Ids
import java.time.DayOfWeek
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.TemporalAdjusters
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.math.roundToLong

/** Durations as the web app writes and reads them (`fmtMins` / `parseDuration`, iOS `TimerStore`). */
object TimeText {
    /** 0m, 45m, 2h, 1h 30m. */
    fun format(minutes: Int): String {
        if (minutes <= 0) return "0m"
        val h = minutes / 60
        val m = minutes % 60
        return listOfNotNull(if (h > 0) "${h}h" else null, if (m > 0) "${m}m" else null).joinToString(" ")
    }

    private val hours = Regex("""(\d+(?:\.\d+)?)\s*h""")
    private val mins = Regex("""(\d+)\s*m""")
    private const val CAP = 100_000

    /** "45", "45m", "1h 30m", "1.5h", "2h" → minutes; 0 when there's nothing to read. */
    fun parse(text: String): Int {
        val s = text.trim().lowercase()
        if (s.isEmpty()) return 0
        s.toDoubleOrNull()?.let { n -> return if (n.isFinite()) n.roundToLong().coerceIn(0, CAP.toLong()).toInt() else 0 }
        var total = 0L
        hours.find(s)?.groupValues?.get(1)?.toDoubleOrNull()?.let { total += (it * 60).roundToLong().coerceAtMost(CAP.toLong()) }
        mins.find(s)?.groupValues?.get(1)?.toLongOrNull()?.let { total += it.coerceAtMost(CAP.toLong()) }
        return total.coerceAtMost(CAP.toLong()).toInt()
    }

    /** Whole minutes since [startedAtMs], at least one (a stopped timer always logs something). */
    fun minutesSince(startedAtMs: Double, nowMs: Long): Int = max(1, ((nowMs - startedAtMs) / 60_000.0).roundToInt())

    /** A running timer's clock: "4:05", "1:02:03". */
    fun clock(startedAtMs: Double, nowMs: Long): String {
        val s = ((nowMs - startedAtMs) / 1000).toLong().coerceAtLeast(0)
        val h = s / 3600
        val m = (s % 3600) / 60
        val sec = s % 60
        return if (h > 0) "%d:%02d:%02d".format(h, m, sec) else "%d:%02d".format(m, sec)
    }

    /** "Xh Ym of Zh" / "X tracked", for the time row. */
    fun summary(tracked: Int, estimate: Int?): String = when {
        estimate != null && estimate > 0 -> "${format(tracked)} of ${format(estimate)}"
        else -> "${format(tracked)} tracked"
    }
}

/**
 * The `sync:apply` writes for time tracking, exactly as iOS `TimerStore` and the web send them:
 * the timer `tasks/<id> {timer:{userId, startedAt}}`, time entries as the whole `timeLogs` array
 * (read-modify-write, in the stored `{id, userId, minutes, at}` shape) and an `activity` row.
 */
object TimeOps {
    /** A REST entry back in the stored shape. */
    fun stored(logs: List<TimeLog>): List<Map<String, Any?>> =
        logs.map { mapOf("id" to it.id, "userId" to it.userId, "minutes" to it.minutes, "at" to it.at) }

    fun entry(me: String, minutes: Int, nowMs: Long, id: String = Ids.make("tl")): Map<String, Any?> =
        mapOf("id" to id, "userId" to me, "minutes" to minutes, "at" to nowMs.toDouble())

    fun activity(taskId: String, text: String, id: String = Ids.make("a")): SyncOp =
        SyncOp("activity", id, mapOf("taskId" to taskId, "text" to text))

    fun start(taskId: String, me: String, nowMs: Long): SyncOp =
        SyncOp("tasks", taskId, mapOf("timer" to mapOf("userId" to me, "startedAt" to nowMs.toDouble())))

    /** Stops [taskId]'s timer and logs the time since [startedAtMs] (at least a minute). */
    fun stop(taskId: String, existing: List<TimeLog>, me: String, startedAtMs: Double, nowMs: Long, newId: (String) -> String = Ids::make): List<SyncOp> {
        val minutes = TimeText.minutesSince(startedAtMs, nowMs)
        return listOf(
            SyncOp("tasks", taskId, mapOf("timer" to null, "timeLogs" to stored(existing) + entry(me, minutes, nowMs, newId("tl")))),
            activity(taskId, "logged " + TimeText.format(minutes), newId("a")),
        )
    }

    fun log(taskId: String, existing: List<TimeLog>, me: String, minutes: Int, nowMs: Long, newId: (String) -> String = Ids::make): List<SyncOp> = listOf(
        SyncOp("tasks", taskId, mapOf("timeLogs" to stored(existing) + entry(me, minutes, nowMs, newId("tl")))),
        activity(taskId, "logged " + TimeText.format(minutes), newId("a")),
    )

    fun remove(taskId: String, existing: List<TimeLog>, entryId: String, newId: (String) -> String = Ids::make): List<SyncOp> = listOf(
        SyncOp("tasks", taskId, mapOf("timeLogs" to stored(existing.filter { it.id != entryId }))),
        activity(taskId, "removed a time entry", newId("a")),
    )

    fun estimate(taskId: String, minutes: Int?, newId: (String) -> String = Ids::make): List<SyncOp> = listOf(
        SyncOp("tasks", taskId, mapOf("estimate" to minutes)),
        activity(taskId, if (minutes != null) "estimated " + TimeText.format(minutes) else "cleared the estimate", newId("a")),
    )
}

/** "today at 3:15 PM", "tomorrow at 9:00 AM", "Mon, Nov 30 at 9:00 AM". */
object ReminderText {
    fun at(atMillis: Long, zone: ZoneId = ZoneId.systemDefault(), now: Instant = Instant.now(), locale: Locale = Locale.getDefault()): String {
        val t = ZonedDateTime.ofInstant(Instant.ofEpochMilli(atMillis), zone)
        val today = ZonedDateTime.ofInstant(now, zone).toLocalDate()
        val time = t.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale))
        val day = when (t.toLocalDate()) {
            today -> "today"
            today.plusDays(1) -> "tomorrow"
            else -> t.format(DateTimeFormatter.ofPattern("EEE, MMM d", locale))
        }
        return "$day at $time"
    }
}

/** A quick "Remind me" choice. */
data class ReminderPreset(val id: String, val label: String, val atMillis: Long)

object ReminderPresets {
    /**
     * Later today (3 hours on, to the quarter hour, same day only), tomorrow at 9:00 and next
     * Monday at 9:00, as iOS `InboxModel.quickReminders`.
     */
    fun quick(now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): List<ReminderPreset> {
        val here = ZonedDateTime.ofInstant(now, zone)
        val laterMs = (ceil((now.toEpochMilli() + 3 * 3_600_000L) / 900_000.0) * 900_000).toLong()
        val later = ZonedDateTime.ofInstant(Instant.ofEpochMilli(laterMs), zone)
        val tomorrow = here.plusDays(1).withHour(9).withMinute(0).withSecond(0).withNano(0)
        val monday = here.with(TemporalAdjusters.next(DayOfWeek.MONDAY)).withHour(9).withMinute(0).withSecond(0).withNano(0)
        return buildList {
            if (later.toLocalDate() == here.toLocalDate()) add(ReminderPreset("later", "Later today", laterMs))
            add(ReminderPreset("tomorrow", "Tomorrow", tomorrow.toInstant().toEpochMilli()))
            add(ReminderPreset("monday", "Next Monday", monday.toInstant().toEpochMilli()))
        }
    }
}
