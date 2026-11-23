package app.taskeni.android.feature.home

import app.taskeni.android.designsystem.TaskRowData
import app.taskeni.android.model.HomeCounts
import app.taskeni.android.model.InboxItem
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.InboxTask
import app.taskeni.android.model.Person
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.ZoneOffset

class HomeModelTest {
    @Test fun glanceUsesServerTotalsWhenSent() {
        val n = GlanceNumbers.of(HomeCounts(overdue = 2, today = 3, upcoming = 4, later = 1, doneToday = 1, assigned = 20, assignedDone = 5))
        assertEquals(10, n.open)
        assertEquals(20, n.total)
        assertEquals(5, n.done)
        assertEquals(2, n.overdue)
        assertEquals(7, n.soon)
        assertEquals(25, n.percent)
    }

    @Test fun glanceFallsBackToDoneToday() {
        val n = GlanceNumbers.of(HomeCounts(overdue = 1, today = 1, upcoming = 0, later = 0, doneToday = 2))
        assertEquals(4, n.total)
        assertEquals(2, n.done)
        assertEquals(50, n.percent)
        assertEquals(0, GlanceNumbers.of(HomeCounts()).percent)
    }

    @Test fun minutesLikeTheWeb() {
        assertEquals("0m", HomeFormat.minutes(0))
        assertEquals("45m", HomeFormat.minutes(45))
        assertEquals("1h", HomeFormat.minutes(60))
        assertEquals("1.5h", HomeFormat.minutes(90))
        assertEquals("5.7h", HomeFormat.minutes(340))
    }

    @Test fun greetingByHour() {
        assertEquals("Good morning, Priya", HomeFormat.greeting(9, "Priya Shah"))
        assertEquals("Good afternoon", HomeFormat.greeting(14, null))
        assertEquals("Good evening, Jun", HomeFormat.greeting(22, "Jun Wei"))
    }

    @Test fun joinAnd() {
        assertEquals("", HomeFormat.joinAnd(emptyList()))
        assertEquals("Dana", HomeFormat.joinAnd(listOf("Dana")))
        assertEquals("Dana, Jun and Amara", HomeFormat.joinAnd(listOf("Dana", "Jun", "Amara")))
    }

    @Test fun relativeTime() {
        val now = 1_800_000_000_000L
        assertEquals("just now", RelTime.text(now - 10_000.0, now, ZoneOffset.UTC))
        assertEquals("1 minute ago", RelTime.text(now - 61_000.0, now, ZoneOffset.UTC))
        assertEquals("3 hours ago", RelTime.text(now - 3 * 3_600_000.0, now, ZoneOffset.UTC))
        assertEquals("4 days ago", RelTime.text(now - 4 * 86_400_000.0, now, ZoneOffset.UTC))
    }

    @Test fun movedText() {
        assertEquals("Moved to tomorrow", TaskQuickActions.movedText("2026-11-24", "2026-11-23"))
        assertEquals("Moved to today", TaskQuickActions.movedText("2026-11-23", "2026-11-23"))
        assertEquals("Due date removed", TaskQuickActions.movedText(null, "2026-11-23"))
    }

    private fun task(id: String, done: Boolean = false, due: String? = null, priority: String = "none", board: String = "b") =
        WorkTask(TaskRowData(id, "K-$id", "Task $id", done, priority, due, null, null), board, "Board $board")

    @Test fun taskSetOrder() {
        val sorted = listOf(
            task("done", done = true, due = "2026-11-01"),
            task("nodate-high", priority = "high"),
            task("late", due = "2026-11-20"),
            task("soon", due = "2026-11-25"),
            task("nodate-urgent", priority = "urgent"),
        ).sortedWith(TaskSets.order).map { it.id }
        assertEquals(listOf("late", "soon", "nodate-urgent", "nodate-high", "done"), sorted)
    }

    @Test fun taskSetSummaryAndSearch() {
        val list = listOf(task("a", due = "2026-11-20", board = "x"), task("b", done = true, board = "y"), task("c", board = "x"))
        assertEquals("3 tasks · 2 boards · 1 overdue · 1 done", TaskSets.summary(list, "2026-11-23"))
        assertTrue(TaskSets.matches(list[0], "task k-a"))
        assertFalse(TaskSets.matches(list[0], "task zebra"))
    }

    @Test fun inboxDigestGroupsByTaskUnreadFirst() {
        val marco = Person("u_marco", "Marco Ruiz")
        val page = InboxPage(
            unread = 2,
            items = listOf(
                InboxItem("n1", "comment", "commented on", at = 300.0, read = true, actor = marco, task = InboxTask("t1", "TSK-1", "Old news")),
                InboxItem("n2", "mention", "mentioned you on", at = 100.0, actor = marco, task = InboxTask("t2", "TSK-2", "Launch brief")),
                InboxItem("n3", "comment", "commented on", at = 200.0, actor = marco, task = InboxTask("t2", "TSK-2", "Launch brief")),
                InboxItem("n4", "done", "completed", at = 400.0, archived = true, task = InboxTask("t3", "TSK-3", "Archived")),
            ),
        )
        val d = HomeInbox.digest(page, now = 500)
        assertTrue(d.loaded)
        assertEquals(2, d.count)
        assertEquals(listOf("t2", "t1"), d.top.map { it.id })
        assertEquals(listOf("n3", "n2"), d.top[0].unreadIds)
        assertEquals("TSK-2", d.top[0].taskRef)
        assertTrue(d.top[0].line.startsWith("Marco commented"))
        assertFalse(HomeInbox.digest(null).loaded)
    }
}
