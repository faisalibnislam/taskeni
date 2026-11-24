package app.taskeni.android.domain

import app.taskeni.android.domain.QuickAddPriority.HIGH
import app.taskeni.android.domain.QuickAddPriority.LOW
import app.taskeni.android.domain.QuickAddPriority.MEDIUM
import app.taskeni.android.domain.QuickAddPriority.NONE
import app.taskeni.android.domain.QuickAddPriority.URGENT
import app.taskeni.android.domain.QuickAddRepeat.Freq.DAILY
import app.taskeni.android.domain.QuickAddRepeat.Freq.MONTHLY
import app.taskeni.android.domain.QuickAddRepeat.Freq.WEEKDAYS
import app.taskeni.android.domain.QuickAddRepeat.Freq.WEEKLY
import app.taskeni.android.domain.QuickAddToken.Kind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// Ported case by case from apple/TaskeniKit/Tests/TaskeniKitTests/QuickAddParserTests.swift (itself
// from src/shared/quickAdd.test.ts) — keep the three in step.
// 2026-10-14 is a Wednesday.
private val ctx = QuickAddContext(
    today = "2026-10-14",
    members = listOf(
        QuickAddMember("u_priya", "Priya Shah", "priya@airly.studio"),
        QuickAddMember("u_lena", "Lena Park", "lena.park@airly.studio"),
        QuickAddMember("u_marcus", "Marcus Lee", "mlee@airly.studio"),
        QuickAddMember("u_sam", "Sam Ortiz"),
        QuickAddMember("u_samantha", "Samantha Cole"),
    ),
    labels = listOf(
        QuickAddLabel("l_email", "Email"),
        QuickAddLabel("l_bug", "Bug"),
        QuickAddLabel("l_follow", "Follow up"),
        QuickAddLabel("l_design", "Design"),
    ),
)

private fun run(input: String) = QuickAdd.parse(input, ctx)

/** "Don't check this field" (Swift's `.none` for a double optional); `null` means "expect nil". */
private object Unchecked

/** Expected fields; null title/priority/assignees/labels mean "don't check". */
private class E(
    val input: String,
    val title: String? = null,
    val due: Any? = Unchecked,
    val time: Any? = Unchecked,
    val priority: QuickAddPriority? = null,
    val assignees: List<String>? = null,
    val labels: List<String>? = null,
    val repeats: Any? = Unchecked,
) {
    /** Failure messages (empty when the case passes). */
    fun check(): List<String> {
        val r = run(input)
        val fails = mutableListOf<String>()
        fun expect(ok: Boolean, what: String, actual: Any?) {
            if (!ok) fails += "$what for \"$input\": got $actual"
        }
        if (title != null) expect(r.title == title, "title (want \"$title\")", "\"${r.title}\"")
        if (due !== Unchecked) expect(r.dueDate == due, "dueDate (want $due)", r.dueDate)
        if (time !== Unchecked) expect(r.dueTime == time, "dueTime (want $time)", r.dueTime)
        if (priority != null) expect(r.priority == priority, "priority (want $priority)", r.priority)
        if (assignees != null) expect(r.assigneeIds == assignees, "assignees (want $assignees)", r.assigneeIds)
        if (labels != null) expect(r.labelIds == labels, "labels (want $labels)", r.labelIds)
        if (repeats !== Unchecked) {
            val rr = repeats as QuickAddRepeat?
            if (rr != null) {
                expect(r.repeat?.freq == rr.freq, "repeat freq (want ${rr.freq})", r.repeat)
                rr.weekdays?.let { expect(r.repeat?.weekdays == it, "repeat weekdays (want $it)", r.repeat) }
                rr.monthDay?.let { expect(r.repeat?.monthDay == it, "repeat monthDay (want $it)", r.repeat) }
            } else {
                expect(r.repeat == null, "no repeat", r.repeat)
            }
        }
        return fails
    }
}

private fun checkAll(cases: List<E>) {
    val fails = cases.flatMap { it.check() }
    assertTrue(fails.joinToString("\n"), fails.isEmpty())
}

private fun rep(freq: QuickAddRepeat.Freq, weekdays: List<Int>? = null, monthDay: Int? = null) = QuickAddRepeat(freq, weekdays, monthDay)

class QuickAddParserTest {
    @Test fun dates() = checkAll(
        listOf(
            E("Pay invoice today", title = "Pay invoice", due = "2026-10-14", time = null),
            E("Pay invoice tomorrow", title = "Pay invoice", due = "2026-10-15"),
            E("Pay invoice tmrw", title = "Pay invoice", due = "2026-10-15"),
            E("Call vendor tonight", title = "Call vendor", due = "2026-10-14", time = "18:00"),
            E("Call vendor tonight at 9pm", title = "Call vendor", due = "2026-10-14", time = "21:00"),
            E("Review what shipped yesterday", title = "Review what shipped yesterday", due = null),
            E("Ship it friday", title = "Ship it", due = "2026-10-16"),
            E("Ship it fri", title = "Ship it", due = "2026-10-16"),
            E("Standup wednesday", title = "Standup", due = "2026-10-21"),
            E("Standup mon", title = "Standup", due = "2026-10-19"),
            E("Demo next friday", title = "Demo", due = "2026-10-23"),
            E("Demo next monday", title = "Demo", due = "2026-10-19"),
            E("Demo this friday", title = "Demo", due = "2026-10-16"),
            E("Demo this wednesday", title = "Demo", due = "2026-10-14"),
            E("Renew domain in 3 days", title = "Renew domain", due = "2026-10-17"),
            E("Renew domain in 2 weeks", title = "Renew domain", due = "2026-10-28"),
            E("Renew domain in a week", title = "Renew domain", due = "2026-10-21"),
            E("Renew domain in 1 month", title = "Renew domain", due = "2026-11-14"),
            E("Plan sprint next week", title = "Plan sprint", due = "2026-10-19"),
            E("Close books next month", title = "Close books", due = "2026-11-01"),
            E("Wrap up eow", title = "Wrap up", due = "2026-10-16"),
            E("Wrap up end of week", title = "Wrap up", due = "2026-10-16"),
            E("Invoice end of the month", title = "Invoice", due = "2026-10-31"),
            E("Invoice eom", title = "Invoice", due = "2026-10-31"),
            E("Launch oct 20", title = "Launch", due = "2026-10-20"),
            E("Launch October 20th", title = "Launch", due = "2026-10-20"),
            E("Launch 20 oct", title = "Launch", due = "2026-10-20"),
            E("Launch 10/20", title = "Launch", due = "2026-10-20"),
            E("Launch 2026-10-20", title = "Launch", due = "2026-10-20"),
            E("Launch oct 1", title = "Launch", due = "2027-10-01"),
            E("Launch 10/1", title = "Launch", due = "2027-10-01"),
            E("Launch jan 5 2028", title = "Launch", due = "2028-01-05"),
            E("Board review May 3", title = "Board review", due = "2027-05-03"),
            E("Plan march 5", title = "Plan", due = "2027-03-05"),
            E("Report due friday", title = "Report", due = "2026-10-16"),
            E("Report due by friday", title = "Report", due = "2026-10-16"),
            E("Send deck on oct 20", title = "Send deck", due = "2026-10-20"),
            E("Buy milk tomorrow.", title = "Buy milk.", due = "2026-10-15"),
        ),
    )

    @Test fun neverGuess() = checkAll(
        listOf(
            E("Email Lena about May", title = "Email Lena about May", due = null),
            E("Join the march", title = "Join the march", due = null),
            E("Wear sun hat to the offsite", title = "Wear sun hat to the offsite", due = null),
            E("Call mom sun", title = "Call mom", due = "2026-10-18"),
            E("Call mom on sun about trip", title = "Call mom about trip", due = "2026-10-18"),
            E("Sat with design to review flows", title = "Sat with design to review flows", due = null),
            E("Launch 2026-02-30", title = "Launch 2026-02-30", due = null),
            E("Send report on time", title = "Send report on time", due = null, time = null),
            E("Next steps doc", title = "Next steps doc", due = null),
            E("Meet at 9 with Lena", title = "Meet at 9 with Lena", time = null),
        ),
    )

    @Test fun times() = checkAll(
        listOf(
            E("Sync at 3pm", title = "Sync", due = null, time = "15:00"),
            E("Sync 3pm", title = "Sync", time = "15:00"),
            E("Sync 3:30 pm", title = "Sync", time = "15:30"),
            E("Sync at 9:05am", title = "Sync", time = "09:05"),
            E("Sync 15:00", title = "Sync", time = "15:00"),
            E("Lunch noon", title = "Lunch", time = "12:00"),
            E("Deploy at midnight", title = "Deploy", due = null, time = "00:00"),
            E("Deploy 12am", title = "Deploy", time = "00:00"),
            E("Deploy 12pm", title = "Deploy", time = "12:00"),
            E("Submit by 5pm", title = "Submit", time = "17:00"),
            E("Sync tomorrow at 3pm", title = "Sync", due = "2026-10-15", time = "15:00"),
        ),
    )

    @Test fun priority() = checkAll(
        listOf(
            E("Fix login !urgent", title = "Fix login", priority = URGENT),
            E("Fix login !high", title = "Fix login", priority = HIGH),
            E("Fix login !med", title = "Fix login", priority = MEDIUM),
            E("Fix login !medium", title = "Fix login", priority = MEDIUM),
            E("Fix login !low", title = "Fix login", priority = LOW),
            E("Fix login !1", title = "Fix login", priority = URGENT),
            E("Fix login !4", title = "Fix login", priority = LOW),
            E("Fix login p2", title = "Fix login", priority = HIGH),
            E("P3 tidy backlog", title = "tidy backlog", priority = MEDIUM),
            E("Fix login !soon", title = "Fix login !soon", priority = NONE),
            E("Convert mp3 files", title = "Convert mp3 files", priority = NONE),
        ),
    )

    @Test fun assignees() = checkAll(
        listOf(
            E("Draft brief @lena", title = "Draft brief", assignees = listOf("u_lena")),
            E("Draft brief @LENA", title = "Draft brief", assignees = listOf("u_lena")),
            E("Draft brief @pri", title = "Draft brief", assignees = listOf("u_priya")),
            E("Draft brief @lenapark", title = "Draft brief", assignees = listOf("u_lena")),
            E("Draft brief @mlee", title = "Draft brief", assignees = listOf("u_marcus")),
            E("Draft brief @lena.park", title = "Draft brief", assignees = listOf("u_lena")),
            E("Draft brief @sam", title = "Draft brief", assignees = listOf("u_sam")),
            E("Draft brief @sa", title = "Draft brief @sa", assignees = emptyList()),
            E("Draft brief @nobody", title = "Draft brief @nobody", assignees = emptyList()),
            E("Pair @lena @marcus, then ship", title = "Pair, then ship", assignees = listOf("u_lena", "u_marcus")),
            E("Email priya@airly.studio", title = "Email priya@airly.studio", assignees = emptyList()),
        ),
    )

    @Test fun labels() = checkAll(
        listOf(
            E("Triage crash #bug", title = "Triage crash", labels = listOf("l_bug")),
            E("Triage crash #BUG #design", title = "Triage crash", labels = listOf("l_bug", "l_design")),
            E("Ping client #\"Follow up\"", title = "Ping client", labels = listOf("l_follow")),
            E("Ping client #follow-up", title = "Ping client", labels = listOf("l_follow")),
            E("Ping client #follow_up today", title = "Ping client", due = "2026-10-14", labels = listOf("l_follow")),
            E("Fix #42 crash", title = "Fix #42 crash", labels = emptyList()),
            E("Tweet #launchday", title = "Tweet #launchday", labels = emptyList()),
            E("Ping #\"Not a label\" now", title = "Ping #\"Not a label\" now", labels = emptyList()),
        ),
    )

    @Test fun repeats() = checkAll(
        listOf(
            E("Water plants daily", title = "Water plants", due = "2026-10-14", repeats = rep(DAILY)),
            E("Water plants every day", title = "Water plants", due = "2026-10-14", repeats = rep(DAILY)),
            E("Check inbox every weekday", title = "Check inbox", due = "2026-10-14", repeats = rep(WEEKDAYS)),
            E("Check inbox weekdays", title = "Check inbox", repeats = rep(WEEKDAYS)),
            E("1:1 every monday", title = "1:1", due = "2026-10-19", repeats = rep(WEEKLY, weekdays = listOf(1))),
            E("every mon and thu at 9am standup", title = "standup", due = "2026-10-15", time = "09:00", repeats = rep(WEEKLY, weekdays = listOf(1, 4))),
            E("Gym every mon, wed, fri", title = "Gym", due = "2026-10-14", repeats = rep(WEEKLY, weekdays = listOf(1, 3, 5))),
            E("Family call every sun", title = "Family call", due = "2026-10-18", repeats = rep(WEEKLY, weekdays = listOf(0))),
            E("Retro weekly", title = "Retro", due = "2026-10-14", repeats = rep(WEEKLY, weekdays = listOf(3))),
            E("Retro weekly on friday", title = "Retro", due = "2026-10-16", repeats = rep(WEEKLY, weekdays = listOf(5))),
            E("Payroll monthly", title = "Payroll", due = "2026-10-14", repeats = rep(MONTHLY, monthDay = 14)),
            E("Payroll every month", title = "Payroll", repeats = rep(MONTHLY, monthDay = 14)),
            E("Rent every month on the 15th", title = "Rent", due = "2026-10-15", repeats = rep(MONTHLY, monthDay = 15)),
            E("Rent every month on the 1st", title = "Rent", due = "2026-11-01", repeats = rep(MONTHLY, monthDay = 1)),
            E("Close every month on the 31st", title = "Close", due = "2026-10-31", repeats = rep(MONTHLY, monthDay = 31)),
            E("Write report daily starting oct 20", title = "Write report starting", due = "2026-10-20", repeats = rep(DAILY)),
            E("Do it every time", title = "Do it every time", repeats = null),
        ),
    )

    @Test fun allFourFields() {
        val r = run("Review launch email tomorrow @lena #email !high")
        assertEquals("Review launch email", r.title)
        assertEquals(listOf("u_lena"), r.assigneeIds)
        assertEquals(listOf("l_email"), r.labelIds)
        assertEquals(HIGH, r.priority)
        assertEquals("2026-10-15", r.dueDate)
        assertNull(r.dueTime)
        assertNull(r.repeat)
    }

    @Test fun firstDateWins() {
        val r = run("Move sync from friday to monday")
        assertEquals("Move sync from to monday", r.title)
        assertEquals("2026-10-16", r.dueDate)
    }

    @Test fun allTokenInputKeepsOriginal() {
        val r = run("  tomorrow !high  ")
        assertEquals("tomorrow !high", r.title)
        assertEquals("2026-10-15", r.dueDate)
        assertEquals(HIGH, r.priority)
    }

    @Test fun punctuationSeams() {
        val a = run("Call Lena, at 3pm, re budget")
        assertEquals("Call Lena, re budget", a.title)
        assertEquals("15:00", a.dueTime)
        val b = run("Wait! check logs, tomorrow")
        assertEquals("Wait! check logs", b.title)
        assertEquals("2026-10-15", b.dueDate)
    }

    @Test fun plainText() {
        val r = run("  Write   the   spec ")
        assertEquals("Write the spec", r.title)
        assertNull(r.dueDate)
        assertEquals(NONE, r.priority)
    }

    @Test fun tokenRanges() {
        val input = "Review launch email tomorrow @lena #email !high"
        val tokens = run(input).tokens
        assertEquals(listOf(Kind.DATE, Kind.ASSIGNEE, Kind.LABEL, Kind.PRIORITY), tokens.map { it.kind })
        assertEquals(listOf("tomorrow", "@lena", "#email", "!high"), tokens.map { input.substring(it.start, it.end) })
        assertEquals(listOf("2026-10-15", "u_lena", "l_email", "high"), tokens.map { it.value })
        assertEquals(listOf("Tomorrow", "Lena Park", "Email", "High"), tokens.map { it.display })
    }

    @Test fun prefixWordsAbsorbed() {
        val input = "Report due by oct 20 at 3:30 pm"
        val tokens = run(input).tokens
        assertEquals(listOf("due by oct 20", "at 3:30 pm"), tokens.map { input.substring(it.start, it.end) })
        assertEquals(listOf("Tue, Oct 20", "3:30 PM"), tokens.map { it.display })
    }

    @Test fun quotedLabelsAndRepeatTokens() {
        val tokens = run("#\"Follow up\" every mon and thu").tokens
        assertEquals(
            listOf(
                QuickAddToken(start = 0, end = 12, kind = Kind.LABEL, value = "l_follow", display = "Follow up"),
                QuickAddToken(start = 13, end = 30, kind = Kind.REPEAT, value = "weekly:1,4", display = "Every Mon & Thu"),
            ),
            tokens,
        )
    }

    @Test fun tokensSorted() {
        assertEquals(listOf(Kind.LABEL, Kind.REPEAT), run("Plan #\"Follow up\" daily").tokens.map { it.kind })
    }

    // MARK: native additions

    @Test fun looseModePassesReferencesThrough() {
        val r = QuickAdd.parse("Write brief tomorrow !high #design @priya", QuickAddContext("2026-10-14"))
        assertEquals("Write brief", r.title)
        assertEquals(listOf("priya"), r.assigneeIds)
        assertEquals(listOf("design"), r.labelIds)
        assertEquals(HIGH, r.priority)
        assertEquals("2026-10-15", r.dueDate)
    }

    @Test fun looseModeKeepsIssueNumbersAndEmails() {
        val r = QuickAdd.parse("Fix #42 for priya@airly.studio", QuickAddContext("2026-10-14"))
        assertEquals("Fix #42 for priya@airly.studio", r.title)
        assertTrue(r.labelIds.isEmpty())
        assertTrue(r.assigneeIds.isEmpty())
    }

    @Test fun dayMath() {
        assertEquals(0, DayMath.toDays("1970-01-01"))
        assertEquals("2028-02-29", DayMath.fromDays(DayMath.toDays("2028-02-29")))
        assertEquals(3, DayMath.weekdayOf("2026-10-14"))
        assertEquals("2027-01-01", DayMath.addDays("2026-12-31", 1))
        assertEquals("2026-02-28", DayMath.addMonths("2026-01-31", 1))
        assertEquals("2025-11-15", DayMath.addMonths("2026-01-15", -2))
    }

    @Test fun newTaskFromParsed() {
        val parsed = QuickAdd.parse("Write brief tomorrow !high #design @priya", QuickAddContext("2026-10-14"))
        val json = NewTask.fromParsed(parsed, board = "b_1").toBody()
        assertEquals("Write brief", json["title"])
        assertEquals("b_1", json["board"])
        assertEquals("2026-10-15", json["due_date"])
        assertEquals("high", json["priority"])
        assertEquals(listOf("design"), json["labels"])
        assertEquals(listOf("priya"), json["assignees"])
        assertNull(json["due_time"])
    }

    // MARK: Android additions

    @Test fun contextFromLocalDate() {
        val r = QuickAdd.parse("Ship it friday", QuickAddContext(java.time.LocalDate.of(2026, 10, 14)))
        assertEquals("2026-10-16", r.dueDate)
    }

    @Test fun todayInZone() {
        val now = java.time.Instant.parse("2026-10-14T23:30:00Z")
        assertEquals("2026-10-14", QuickAdd.today(java.time.ZoneOffset.UTC, now))
        assertEquals("2026-10-15", QuickAdd.today(java.time.ZoneId.of("Asia/Dhaka"), now))
    }

    @Test fun tokenOffsetsAreUtf16() {
        // An emoji is two UTF-16 units, as in JavaScript and NSString.
        val input = "🚀 Launch tomorrow"
        val token = run(input).tokens.single()
        assertEquals("tomorrow", input.substring(token.start, token.end))
        assertEquals(10, token.start)
    }

    @Test fun repeatDisplays() {
        val r = run("Standup every mon, wed and fri").tokens.single { it.kind == Kind.REPEAT }
        assertEquals("Every Mon, Wed & Fri", r.display)
        assertEquals("weekly:1,3,5", r.value)
        val m = run("Rent every month on the 2nd").tokens.single { it.kind == Kind.REPEAT }
        assertEquals("Every month on the 2nd", m.display)
        assertEquals("monthly:2", m.value)
    }

    @Test fun strictModeLeavesReferencesInTitle() {
        val r = QuickAdd.parse("Write brief #nope @someone !high", QuickAddContext("2026-10-14", emptyList(), emptyList()))
        assertEquals("Write brief #nope @someone", r.title)
        assertEquals(HIGH, r.priority)
        assertTrue(r.labelIds.isEmpty() && r.assigneeIds.isEmpty())
    }
}
