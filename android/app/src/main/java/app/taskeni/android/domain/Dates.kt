package app.taskeni.android.domain

import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId

// Date math on "YYYY-MM-DD" day strings, shared by the quick-add parser and DueText.
// Port of `DayMath` in apple/TaskeniKit/Sources/TaskeniKit/QuickAdd/QuickAddParser.swift.
// Weekdays use 0 = Sun … 6 = Sat (the web and Swift convention), not java.time's 1 = Mon … 7 = Sun.

/** A "YYYY-MM-DD" string for [date]. */
internal fun LocalDate.toDay(): String = DayMath.ymd(year, monthValue, dayOfMonth)

object DayMath {
    fun pad(n: Int): String = if (n < 10) "0$n" else "$n"
    fun ymd(y: Int, m: Int, d: Int): String = "$y-${pad(m)}-${pad(d)}"

    /** Today as "YYYY-MM-DD" in [zone]. */
    fun today(zone: ZoneId = ZoneId.systemDefault(), now: Instant = Instant.now()): String =
        now.atZone(zone).toLocalDate().toDay()

    /** (year, month, day) of a day string; missing or bad parts fall back to 1970 / 1 / 1. */
    fun parts(iso: String): Triple<Int, Int, Int> {
        val p = iso.split("-").map { it.toAsciiIntOrNull() ?: 0 }
        return Triple(p.getOrElse(0) { 1970 }, p.getOrElse(1) { 1 }, p.getOrElse(2) { 1 })
    }

    private fun dateOrThrow(iso: String): LocalDate {
        val (y, m, d) = parts(iso)
        // Day strings are produced by this code or come from the server, so they're valid; clamp
        // the day like a lenient calendar would rather than crash on a stray "02-30".
        val ym = YearMonth.of(y, m.coerceIn(1, 12))
        return ym.atDay(d.coerceIn(1, ym.lengthOfMonth()))
    }

    /** Days since 1970-01-01. */
    fun toDays(iso: String): Int = dateOrThrow(iso).toEpochDay().toInt()

    fun fromDays(n: Int): String = LocalDate.ofEpochDay(n.toLong()).toDay()

    fun addDays(iso: String, n: Int): String = dateOrThrow(iso).plusDays(n.toLong()).toDay()

    /** 0 = Sunday … 6 = Saturday. */
    fun weekdayOf(iso: String): Int = dateOrThrow(iso).dayOfWeek.value % 7

    fun daysInMonth(y: Int, m: Int): Int = YearMonth.of(y, m).lengthOfMonth()

    fun isValidYmd(y: Int, m: Int, d: Int): Boolean = m in 1..12 && d >= 1 && d <= daysInMonth(y, m)

    /** [n] months on from [iso], keeping the day (or [dayOverride]) clamped to the month's length. */
    fun addMonths(iso: String, n: Int, dayOverride: Int? = null): String {
        val (y, m, d) = parts(iso)
        val total = y * 12 + (m - 1) + n
        val ny = Math.floorDiv(total, 12)
        val nm = total - ny * 12 + 1
        return ymd(ny, nm, minOf(dayOverride ?: d, daysInMonth(ny, nm)))
    }

    /** First date ≥ today (or > today when [excludeToday]) falling on weekday [wd]. */
    fun nextWeekday(today: String, wd: Int, excludeToday: Boolean): String {
        var diff = (wd - weekdayOf(today) + 7) % 7
        if (diff == 0 && excludeToday) diff = 7
        return addDays(today, diff)
    }

    /** Monday of the week after today's (weeks run Mon–Sun). */
    fun nextWeekMonday(today: String): String {
        val diff = (1 - weekdayOf(today) + 7) % 7
        return addDays(today, if (diff == 0) 7 else diff)
    }

    fun nextMonthDay(today: String, monthDay: Int): String {
        val (y, m, d) = parts(today)
        val thisMonth = minOf(monthDay, daysInMonth(y, m))
        if (thisMonth >= d) return ymd(y, m, thisMonth)
        return addMonths(ymd(y, m, 1), 1, dayOverride = monthDay)
    }

    /** Month/day without a year rolls to next year once it has passed. */
    fun rollMonthDay(today: String, m: Int, d: Int, year: Int?): String? {
        if (year != null) return if (isValidYmd(year, m, d)) ymd(year, m, d) else null
        val ty = parts(today).first
        if (isValidYmd(ty, m, d) && ymd(ty, m, d) >= today) return ymd(ty, m, d)
        return if (isValidYmd(ty + 1, m, d)) ymd(ty + 1, m, d) else null
    }

    fun endOfMonth(today: String): String {
        val (y, m, _) = parts(today)
        return ymd(y, m, daysInMonth(y, m))
    }
}

/** Like Swift's `Int(String)`: ASCII digits with an optional sign only (Kotlin's toIntOrNull also takes other scripts' digits). */
internal fun String.toAsciiIntOrNull(): Int? {
    if (isEmpty()) return null
    val digits = if (this[0] == '+' || this[0] == '-') substring(1) else this
    if (digits.isEmpty() || digits.any { it !in '0'..'9' }) return null
    return toIntOrNull()
}
