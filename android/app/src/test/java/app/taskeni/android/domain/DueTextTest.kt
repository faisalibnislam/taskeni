package app.taskeni.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// DueText (apple/iOSApp/Engine/EngineSupport.swift) and DueStatus (apple/iOSApp/Components/TaskParts.swift).
// 2026-10-14 is a Wednesday.
class DueTextTest {
    private val today = "2026-10-14"

    @Test fun labels() {
        assertEquals("Today", DueText.label("2026-10-14", today))
        assertEquals("Tomorrow", DueText.label("2026-10-15", today))
        assertEquals("Yesterday", DueText.label("2026-10-13", today))
        assertEquals("Friday", DueText.label("2026-10-16", today))
        assertEquals("Tuesday", DueText.label("2026-10-20", today))
        assertEquals("Oct 21", DueText.label("2026-10-21", today))
        assertEquals("Oct 1", DueText.label("2026-10-01", today))
        assertEquals("Jan 5, 2027", DueText.label("2027-01-05", today))
        assertEquals("soon", DueText.label("soon", today))
        assertEquals("2026-02-30", DueText.label("2026-02-30", today))
    }

    @Test fun shortAndDays() {
        assertEquals("Oct 21", DueText.short("2026-10-21"))
        assertEquals(7, DueText.days(today, "2026-10-21"))
        assertEquals(-14, DueText.days(today, "2026-09-30"))
        assertEquals(366, DueText.days("2027-10-14", "2028-10-14"))
        assertNull(DueText.days(today, "nope"))
    }

    @Test fun times() {
        assertEquals("3:00 PM", DueText.time("15:00"))
        assertEquals("9:05 AM", DueText.time("09:05"))
        assertEquals("12:00 AM", DueText.time("00:00"))
        assertEquals("15:00", DueText.time("15:00", DueFormat(is24Hour = true)))
        assertNull(DueText.time("3pm"))
        assertNull(DueText.time("9:05"))
        assertNull(DueText.time(null))
    }

    @Test fun dayArithmetic() {
        assertEquals("2027-01-01", DueText.add(1, "2026-12-31"))
        assertEquals("bad", DueText.add(1, "bad"))
        assertEquals("2026-10-19", DueText.nextWeek("2026-10-14")) // Wednesday
        assertEquals("2026-10-26", DueText.nextWeek("2026-10-19")) // Monday
        assertEquals("2026-10-19", DueText.nextWeek("2026-10-18")) // Sunday
    }

    @Test fun pickerMillisRoundTrip() {
        val ms = DueText.pickerMillis("2026-10-14")!!
        assertEquals(1_791_936_000_000L, ms)
        assertEquals("2026-10-14", DueText.day(fromPickerMillis = ms))
        assertNull(DueText.pickerMillis(null))
    }

    @Test fun statuses() {
        assertEquals(DueStatus(DueStatus.Kind.NONE, "", "No due date"), DueStatus.of(null, today = today))
        assertEquals(
            DueStatus(DueStatus.Kind.OVERDUE, "Oct 1", "Overdue, was due Oct 1"),
            DueStatus.of("2026-10-01", today = today),
        )
        assertEquals(
            DueStatus(DueStatus.Kind.TODAY, "Today, 3:00 PM", "Due today, 3:00 PM"),
            DueStatus.of("2026-10-14", time = "15:00", today = today),
        )
        assertEquals(DueStatus(DueStatus.Kind.TOMORROW, "Tomorrow", "Due tomorrow"), DueStatus.of("2026-10-15", today = today))
        assertEquals(DueStatus(DueStatus.Kind.SOON, "Oct 21", "Due Oct 21"), DueStatus.of("2026-10-21", today = today))
        assertEquals(DueStatus(DueStatus.Kind.LATER, "Oct 22", "Due Oct 22"), DueStatus.of("2026-10-22", today = today))
        assertEquals(
            DueStatus(DueStatus.Kind.DONE, "Yesterday", "Was due Yesterday"),
            DueStatus.of("2026-10-13", done = true, today = today),
        )
    }

    @Test fun localizedFormat() {
        val de = DueFormat(
            locale = java.util.Locale.GERMANY,
            monthDayPattern = "d. MMM",
            monthDayYearPattern = "d. MMM y",
            is24Hour = true,
            strings = DueStrings(today = "Heute"),
        )
        assertEquals("Heute", DueText.label("2026-10-14", today, de))
        assertEquals("Freitag", DueText.label("2026-10-16", today, de))
        assertEquals("21. Okt.", DueText.label("2026-10-21", today, de))
        assertEquals("15:00", DueText.time("15:00", de))
    }
}
