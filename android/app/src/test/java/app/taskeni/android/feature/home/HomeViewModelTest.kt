package app.taskeni.android.feature.home

import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.async
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36])
class HomeViewModelTest {
    private lateinit var g: HomeTestGraph

    @Before fun setUp() {
        Dispatchers.setMain(UnconfinedTestDispatcher())
        g = HomeTestGraph(ApplicationProvider.getApplicationContext())
    }

    @After fun tearDown() = Dispatchers.resetMain()

    private fun vm() = HomeViewModel(g.home, g.inbox, g.boards, g.refresher, g.quick, g.messages)

    private suspend fun HomeViewModel.await(predicate: (HomeUiState) -> Boolean): HomeUiState =
        // Real time: runTest's virtual clock would skip past the timeout while the cache works on Default.
        withContext(Dispatchers.Default) { withTimeout(10_000) { state.first(predicate) } }

    @Test fun loadsTheDemoWorkspace() = runTest {
        val s = vm().await { it.loaded && it.mine != null && it.inbox.loaded }
        assertEquals("2026-11-23", s.today)
        val glance = s.glance!!
        assertEquals(2, glance.overdue)
        // Overdue first, then today: "Send October invoices" was due two days ago.
        assertEquals("Send October invoices", s.yourTasks.getValue(YourTasksTab.All).first().row.title)
        assertTrue(s.yourTasks.getValue(YourTasksTab.NoDate).all { it.row.dueDate == null })
        val mine = s.mine!!
        assertEquals(7, mine.week.size)
        assertTrue(mine.week.first().today)
        assertEquals("Holding up TSK-20 for Amara", mine.blocking.single().detail)
        assertEquals(listOf("Marketing", "Website", "Operations"), mine.boards.map { it.name })
        assertEquals(HomeFormat.Health.Risk, mine.boards.last().health)
        assertTrue(s.subtitle!!.contains("Priya"))
    }

    @Test fun markingDoneIsOptimisticAndOffersUndo() = runTest {
        val vm = vm()
        val s = vm.await { it.loaded }
        val task = s.yourTasks.getValue(YourTasksTab.Overdue).first()
        val message = async(start = CoroutineStart.UNDISPATCHED) { g.messages.messages.first() }
        vm.setDone(task, true)
        val after = vm.await { st -> st.yourTasks.getValue(YourTasksTab.Overdue).none { it.id == task.id && !it.row.done } }
        assertTrue(after.yourTasks.getValue(YourTasksTab.Overdue).none { it.id == task.id && !it.row.done })
        val m = withContext(Dispatchers.Default) { withTimeout(5_000) { message.await() } }
        assertEquals("Marked done", m.text)
        assertEquals("Undo", m.actionLabel)
        // Undo puts it back.
        m.action?.invoke()
        g.home.refresh()
        vm.await { st -> st.yourTasks.getValue(YourTasksTab.Overdue).any { it.id == task.id && !it.row.done } }
    }

    @Test fun taskSetsFollowTheSource() = runTest {
        val vm = vm()
        vm.await { it.mine != null }
        vm.openSet(TaskSetSource.Overdue)
        val set = vm.await { it.taskSet != null }.taskSet!!
        assertEquals("Overdue", set.title)
        assertEquals(2, set.tasks.size)
        assertTrue(set.summary.startsWith("2 tasks"))
        vm.openSet(null)
        assertNull(vm.await { it.taskSet == null }.taskSet)
    }

    @Test fun rescheduleMovesTheTask() = runTest {
        val vm = vm()
        val s = vm.await { it.loaded }
        val task = s.yourTasks.getValue(YourTasksTab.Overdue).first()
        vm.reschedule(task, "2026-11-24")
        vm.await { st -> st.yourTasks.getValue(YourTasksTab.Soon).any { it.id == task.id && it.row.dueDate == "2026-11-24" } }
    }
}
