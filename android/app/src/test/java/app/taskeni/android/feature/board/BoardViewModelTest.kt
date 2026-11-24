package app.taskeni.android.feature.board

import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.data.CacheKeys
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardList
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.time.YearMonth

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36])
class BoardViewModelTest {
    private val main = UnconfinedTestDispatcher()
    private val today = LocalDate.of(2026, 11, 23)
    private lateinit var g: BoardTestGraph
    private lateinit var prefs: MemoryViewPrefs

    @Before fun setUp() {
        Dispatchers.setMain(main)
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        g = BoardTestGraph(context, today)
        prefs = MemoryViewPrefs(context)
    }

    @After fun tearDown() = Dispatchers.resetMain()

    private fun vm(id: String = "b_marketing", view: String? = null) =
        BoardViewModel(BoardArgs(id, "Marketing", view), g.board, g.boards, g.home, g.tasks, prefs, g.messages)

    private suspend fun <T> StateFlow<T>.until(p: (T) -> Boolean): T = first(p)

    @Test fun loadsTheBoardIntoColumnsSectionsAndCalendar() = runTest(main) {
        g.start()
        val vm = vm()
        val s = vm.state.until { it.loaded && it.viewResolved }
        assertEquals("Marketing", s.name)
        assertEquals(listOf("To do", "In progress", "Review", "Done"), s.built.columns.map { it.name })
        val review = s.built.columns.first { it.name == "Review" }
        assertEquals(3, review.wipLimit)
        assertEquals("1/3", review.countText)
        assertTrue(s.built.columns.last().completes)
        // To do is ordered by `order`.
        assertEquals(listOf("TSK-21", "TSK-30", "TSK-33"), s.built.columns.first().cards.map { it.key })
        // List view: the empty completion list is hidden, done tasks sit in a collapsed Done section.
        assertEquals(listOf("To do", "In progress", "Review", "Done"), s.built.sections.map { it.title })
        assertTrue(s.built.sections.last().isDone)
        assertTrue(ListSection.DONE_SECTION in s.folded)
        // Calendar: this month, today selected, launch brief due today.
        val cal = s.calendar!!
        assertEquals(YearMonth.of(2026, 11), cal.month)
        assertEquals("2026-11-23", cal.selected)
        assertTrue(cal.selectedTasks.any { it.key == "TSK-12" })
        assertTrue(cal.undated.any { it.key == "TSK-30" })
    }

    @Test fun requestedViewWinsAndIsRemembered() = runTest(main) {
        g.start()
        prefs.saved["b_marketing"] = BoardView.Calendar
        assertEquals(BoardView.Calendar, vm().state.until { it.viewResolved }.view)
        assertEquals(BoardView.List, vm(view = "list").state.until { it.viewResolved }.view)
        assertEquals(BoardView.List, prefs.saved["b_marketing"])
        val v = vm()
        v.state.until { it.viewResolved }
        v.selectView(BoardView.Board)
        assertEquals(BoardView.Board, v.state.until { it.view == BoardView.Board }.view)
        assertEquals(BoardView.Board, prefs.saved["b_marketing"])
    }

    @Test fun moveReordersAndCompletesInTheDoneList() = runTest(main) {
        g.start()
        val vm = vm()
        val collector = launch { vm.state.collect {} }
        vm.state.until { it.loaded }
        // Draft September product notes (To do, first) to the top of In progress.
        vm.move("t7", "l_m2", 0)
        var s = vm.state.until { st -> st.built.columns[1].cards.firstOrNull()?.id == "t7" }
        assertEquals(listOf("TSK-21", "TSK-12", "TSK-20"), s.built.columns[1].cards.map { it.key })
        // Into the completion list: done.
        vm.move("t7", "l_m4", null)
        s = vm.state.until { st -> st.built.columns[3].cards.any { it.id == "t7" } }
        assertTrue(s.built.columns[3].cards.first { it.id == "t7" }.done)
        // And the server agrees.
        assertTrue(g.demo.board("b_marketing").tasks.first { it.id == "t7" }.done)
        collector.cancel()
    }

    @Test fun addCardParsesTheLineAndLandsInTheList() = runTest(main) {
        g.start()
        val vm = vm()
        val collector = launch { vm.state.collect {} }
        vm.state.until { it.loaded }
        vm.addCard("l_m1", "Write the FAQ !high tomorrow")
        val s = vm.state.until { st -> st.built.columns[0].cards.any { it.title == "Write the FAQ" && !it.pending } }
        val card = s.built.columns[0].cards.first { it.title == "Write the FAQ" }
        assertEquals("high", card.priority)
        assertEquals("2026-11-24", card.dueDate)
        assertTrue(s.built.columns.flatMap { it.cards }.none { it.pending })
        collector.cancel()
    }

    @Test fun refusedAddStaysAsADraft() = runTest(main) {
        g.start()
        // A board the server doesn't know: cached, so it shows, but adds are refused.
        g.cache.put(CacheKeys.board("b_ghost"), BoardDetail.serializer(), BoardDetail("b_ghost", "Ghost", lists = listOf(BoardList("l_x", "Inbox"))))
        val vm = vm("b_ghost")
        val collector = launch { vm.state.collect {} }
        vm.state.until { it.loaded }
        vm.addCard("l_x", "Call the printer")
        val s = vm.state.until { it.drafts.isNotEmpty() }
        assertEquals("Call the printer", s.drafts.single().task.title)
        assertEquals("Inbox", s.drafts.single().listName)
        vm.discardDraft(s.drafts.single().id)
        assertTrue(vm.state.until { it.drafts.isEmpty() }.drafts.isEmpty())
        collector.cancel()
    }

    @Test fun calendarPagesAndComesBackToToday() = runTest(main) {
        g.start()
        val vm = vm()
        val collector = launch { vm.state.collect {} }
        vm.state.until { it.loaded }
        vm.shiftMonth(1)
        var cal = vm.state.until { it.calendar?.month == YearMonth.of(2026, 12) }.calendar!!
        assertEquals("2026-12-01", cal.selected)
        assertFalse(cal.isCurrentMonth)
        vm.selectDay("2026-12-15")
        cal = vm.state.until { it.calendar?.selected == "2026-12-15" }.calendar!!
        assertTrue(cal.weeks.flatten().single { it?.isSelected == true }!!.iso == "2026-12-15")
        vm.goToToday()
        cal = vm.state.until { it.calendar?.month == YearMonth.of(2026, 11) }.calendar!!
        assertEquals("2026-11-23", cal.selected)
        collector.cancel()
    }

    @Test fun setDoneMarksTheCardAndOffersUndo() = runTest(main) {
        g.start()
        val vm = vm()
        val collector = launch { vm.state.collect {} }
        val message = async { g.messages.messages.first().text }
        vm.state.until { it.loaded }
        vm.setDone("t3", true)
        val s = vm.state.until { st -> st.built.columns.flatMap { it.cards }.firstOrNull { it.id == "t3" }?.done == true }
        assertTrue(s.built.sections.last().rows.any { it.id == "t3" })
        assertEquals("Marked done", message.await())
        collector.cancel()
    }
}
