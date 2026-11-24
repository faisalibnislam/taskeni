package app.taskeni.android.feature.board

import app.taskeni.android.data.NewTask
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardList
import app.taskeni.android.model.BoardTask
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.Person
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.YearMonth
import java.util.Locale

class BoardBuilderTest {
    private val today = "2026-11-23"
    private val board = BoardDetail(
        id = "b", name = "B", completionListId = "l3",
        lists = listOf(BoardList("l1", "To do"), BoardList("l2", "Doing", wipLimit = 1), BoardList("l3", "Done")),
        labels = listOf(LabelTag("lb", "Bug", "red")),
        people = listOf(Person("u1", "Priya Shah")),
        tasks = listOf(
            BoardTask("a", "K-1", "A", "l1", order = 2.0, dueDate = "2026-11-20"),
            BoardTask("b", "K-2", "B", "l1", order = 1.0, dueDate = "2026-11-25", dueTime = "15:00", labelIds = listOf("lb"), assigneeIds = listOf("u1")),
            BoardTask("c", "K-3", "C", "l2", order = 1.0),
            BoardTask("d", "K-4", "D", "l2", order = 2.0, dueDate = "2026-11-25", dueTime = "09:00"),
            BoardTask("e", "K-5", "E", "l3", order = 1.0, done = true, completedAt = 10.0),
            BoardTask("sub", "K-6", "Sub", "l1", order = 0.5, parentId = "a"),
        ),
    )

    @Test fun groupsByListInOrderWithoutSubtasks() {
        val b = BoardBuilder.build(board, today)
        assertEquals(listOf("K-2", "K-1"), b.columns[0].cards.map { it.key })
        assertEquals(5, b.total)
        assertTrue(b.columns[1].overLimit)
        assertEquals("2/1", b.columns[1].countText)
        assertTrue(b.columns[2].completes)
        val k2 = b.columns[0].cards.first()
        assertEquals(listOf("Bug"), k2.labels.map { it.name })
        assertEquals(listOf("Priya Shah"), k2.people.map { it.name })
        assertTrue(k2.spoken.startsWith("B, "))
        assertTrue("assigned to Priya Shah" in k2.spoken)
    }

    @Test fun listSectionsHideAnEmptyCompletionListAndCollectDone() {
        val b = BoardBuilder.build(board, today)
        assertEquals(listOf("To do", "Doing", "Done"), b.sections.map { it.title })
        assertTrue(b.sections.last().isDone)
        assertEquals(listOf("e"), b.sections.last().rows.map { it.id })
    }

    @Test fun calendarGroupsByDaySortedByTime() {
        val b = BoardBuilder.build(board, today)
        assertEquals(listOf("d", "b"), b.byDay["2026-11-25"]!!.map { it.id })
        assertEquals(listOf("c"), b.undated.map { it.id })
    }

    @Test fun monthStartsOnMondayAndMarksOverdueDays() {
        val b = BoardBuilder.build(board, today)
        val cal = BoardBuilder.calendar(YearMonth.of(2026, 11), today, today, b.byDay, b.undated, Locale.US)
        // 1 November 2026 is a Sunday: six blanks before it.
        assertEquals(6, cal.weeks.first().takeWhile { it == null }.size)
        assertEquals(listOf("M", "T", "W", "T", "F", "S", "S"), cal.weekdays)
        assertEquals("November 2026", cal.title)
        assertEquals("Monday, November 23", cal.selectedTitle)
        val cells = cal.weeks.flatten().filterNotNull()
        assertTrue(cells.first { it.iso == "2026-11-20" }.overdue)
        assertFalse(cells.first { it.iso == "2026-11-25" }.overdue)
        assertTrue(cells.first { it.iso == today }.isToday)
        assertTrue(cal.weeks.all { it.size == 7 })
        assertEquals("Wednesday, November 25, 2 tasks", cells.first { it.iso == "2026-11-25" }.spoken)
    }

    @Test fun pagingSelectsTodayOrTheFirst() {
        assertEquals("2026-12-01", BoardBuilder.selectionAfterPaging(YearMonth.of(2026, 12), today))
        assertEquals(today, BoardBuilder.selectionAfterPaging(YearMonth.of(2026, 11), today))
    }

    @Test fun effectiveMoveSkipsNoOpsAndClamps() {
        val cols = BoardBuilder.build(board, today).columns
        assertNull(BoardBuilder.effectiveMove(cols, "b", "l1", 0))
        assertEquals(1, BoardBuilder.effectiveMove(cols, "b", "l1", 1))
        assertEquals(2, BoardBuilder.effectiveMove(cols, "a", "l2", null))
        assertEquals(0, BoardBuilder.effectiveMove(cols, "a", "l3", -4))
        assertNull(BoardBuilder.effectiveMove(cols, "a", "missing", 0))
    }

    @Test fun pendingAddsShowLastAndFaded() {
        val p = PendingAdd("pending-x", NewTask(board = "b", title = "New", list = "l1", labels = listOf("bug")), "x")
        val b = BoardBuilder.build(board, today, listOf(p))
        val last = b.columns[0].cards.last()
        assertEquals("pending-x", last.id)
        assertTrue(last.pending)
        assertEquals(listOf("Bug"), last.labels.map { it.name })
    }
}
