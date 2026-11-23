package app.taskeni.android.domain

import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

// Port of `DueText` (apple/iOSApp/Engine/EngineSupport.swift) and the logic of `DueStatus`
// (apple/iOSApp/Components/TaskParts.swift). Due dates arrive as "YYYY-MM-DD" in the workspace's
// zone; "today" comes from the server. Pure JVM: the Android layer passes the locale, the
// device's 12/24-hour setting, best-fit date patterns and translated strings in a [DueFormat].

/** The words DueText and DueStatus use. Defaults are the English source strings. */
data class DueStrings(
    val today: String = "Today",
    val tomorrow: String = "Tomorrow",
    val yesterday: String = "Yesterday",
    val noDueDate: String = "No due date",
    val dueToday: String = "Due today",
    val dueTomorrow: String = "Due tomorrow",
    val wasDue: (String) -> String = { "Was due $it" },
    val overdueWasDue: (String) -> String = { "Overdue, was due $it" },
    val due: (String) -> String = { "Due $it" },
)

/**
 * How dates and times are written. On Android pass
 * `DateFormat.getBestDateTimePattern(locale, "MMMd")` / `"yMMMd"` and `DateFormat.is24HourFormat(context)`.
 */
data class DueFormat(
    val locale: Locale = Locale.US,
    /** "Oct 10". */
    val monthDayPattern: String = "MMM d",
    /** "Oct 10, 2027". */
    val monthDayYearPattern: String = "MMM d, y",
    /** "Friday". */
    val weekdayPattern: String = "EEEE",
    val is24Hour: Boolean = false,
    val strings: DueStrings = DueStrings(),
) {
    internal val monthDay: DateTimeFormatter by lazy { DateTimeFormatter.ofPattern(monthDayPattern, locale) }
    internal val monthDayYear: DateTimeFormatter by lazy { DateTimeFormatter.ofPattern(monthDayYearPattern, locale) }
    internal val weekday: DateTimeFormatter by lazy { DateTimeFormatter.ofPattern(weekdayPattern, locale) }
    internal val time: DateTimeFormatter by lazy { DateTimeFormatter.ofPattern(if (is24Hour) "HH:mm" else "h:mm a", locale) }

    companion object {
        val ENGLISH = DueFormat()
    }
}

object DueText {
    private val DAY = Regex("""^(\d{1,4})-(\d{1,2})-(\d{1,2})$""")

    /** Parses "yyyy-MM-dd"; null when it isn't a real calendar day. */
    fun date(s: String?): LocalDate? {
        val m = s?.let { DAY.matchEntire(it) } ?: return null
        val (y, mo, d) = m.destructured
        return if (DayMath.isValidYmd(y.toInt(), mo.toInt(), d.toInt())) LocalDate.of(y.toInt(), mo.toInt(), d.toInt()) else null
    }

    fun string(d: LocalDate): String = d.toDay()

    /** The calendar day it is now in [zone] (the device's "today", not the server's). */
    fun local(zone: ZoneId = ZoneId.systemDefault(), now: Instant = Instant.now()): String = DayMath.today(zone, now)

    fun days(from: String, to: String): Int? {
        val a = date(from) ?: return null
        val b = date(to) ?: return null
        return ChronoUnit.DAYS.between(a, b).toInt()
    }

    /**
     * Today, Tomorrow, Yesterday, a weekday within the week, then "Oct 10" (with the year when
     * it isn't this year).
     */
    fun label(due: String, today: String, format: DueFormat = DueFormat.ENGLISH): String {
        val d = days(today, due) ?: return due
        val date = date(due) ?: return due
        return when (d) {
            0 -> format.strings.today
            1 -> format.strings.tomorrow
            -1 -> format.strings.yesterday
            in 2..6 -> format.weekday.format(date)
            else -> {
                val sameYear = due.take(4) == today.take(4)
                (if (sameYear) format.monthDay else format.monthDayYear).format(date)
            }
        }
    }

    /** "Oct 10" (always short, for tight places). */
    fun short(due: String, format: DueFormat = DueFormat.ENGLISH): String {
        val date = date(due) ?: return due
        return format.monthDay.format(date)
    }

    /** "15:00" → "3:00 PM" (or "15:00" with a 24-hour clock). Null unless it's "HH:mm". */
    fun time(hhmm: String?, format: DueFormat = DueFormat.ENGLISH): String? {
        if (hhmm == null || hhmm.length != 5) return null
        val h = hhmm.take(2).toAsciiIntOrNull() ?: return null
        val m = hhmm.takeLast(2).toAsciiIntOrNull() ?: return null
        // Out-of-range parts roll over like Calendar.date(from:) does ("24:30" → 12:30 AM).
        val t = LocalTime.MIDNIGHT.plusMinutes(h * 60L + m)
        return format.time.format(t)
    }

    fun add(days: Int, to: String): String {
        val d = date(to) ?: return to
        return d.plusDays(days.toLong()).toDay()
    }

    /** The Monday after [today] (a week on when today is a Monday). */
    fun nextWeek(today: String): String {
        val d = date(today) ?: return today
        val weekday = d.dayOfWeek.value % 7 + 1 // 1 = Sunday, like Calendar
        val ahead = (9 - weekday) % 7
        return add(if (ahead == 0) 7 else ahead, today)
    }

    /** A day as UTC-midnight epoch millis, the form Material 3's DatePicker uses, and back. */
    fun pickerMillis(day: String?): Long? = date(day)?.atStartOfDay(ZoneOffset.UTC)?.toInstant()?.toEpochMilli()

    fun day(fromPickerMillis: Long): String = Instant.ofEpochMilli(fromPickerMillis).atZone(ZoneOffset.UTC).toLocalDate().toDay()
}

/**
 * How a due date reads and what colour it takes: overdue in danger, today in warning, soon and
 * later in secondary. [spoken] is the longer phrase for TalkBack.
 */
data class DueStatus(val kind: Kind, val text: String, val spoken: String) {
    enum class Kind { NONE, DONE, OVERDUE, TODAY, TOMORROW, SOON, LATER }

    companion object {
        fun of(
            due: String?,
            time: String? = null,
            done: Boolean = false,
            today: String,
            format: DueFormat = DueFormat.ENGLISH,
        ): DueStatus {
            val s = format.strings
            if (due == null) return DueStatus(Kind.NONE, "", s.noDueDate)
            val label = DueText.label(due, today, format)
            val clock = DueText.time(time, format)
            val withTime = clock?.let { "$label, $it" } ?: label
            val days = DueText.days(today, due) ?: 0
            if (done) return DueStatus(Kind.DONE, withTime, s.wasDue(withTime))
            return when {
                days < 0 -> DueStatus(Kind.OVERDUE, withTime, s.overdueWasDue(withTime))
                days == 0 -> DueStatus(Kind.TODAY, withTime, s.dueToday + (clock?.let { ", $it" } ?: ""))
                days == 1 -> DueStatus(Kind.TOMORROW, withTime, s.dueTomorrow)
                days in 2..7 -> DueStatus(Kind.SOON, withTime, s.due(withTime))
                else -> DueStatus(Kind.LATER, withTime, s.due(withTime))
            }
        }
    }
}
