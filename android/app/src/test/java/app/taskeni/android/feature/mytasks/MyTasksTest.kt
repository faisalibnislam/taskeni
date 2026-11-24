package app.taskeni.android.feature.mytasks

import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.feature.home.DemoFixtures
import app.taskeni.android.feature.home.HomeTestGraph
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** My tasks' grouping, filters and view model, over the demo workspace. */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36])
class MyTasksTest {
    private lateinit var g: HomeTestGraph
    private val data = DemoFixtures.load()

    @Before fun setUp() {
        Dispatchers.setMain(UnconfinedTestDispatcher())
        g = HomeTestGraph(ApplicationProvider.getApplicationContext())
        ApplicationProvider.getApplicationContext<android.content.Context>().getSharedPreferences("my_tasks", 0).edit().clear().commit()
    }

    @After fun tearDown() = Dispatchers.resetMain()

    /** Waits in real time (runTest's virtual clock would skip past a timeout while the cache works on Default). */
    private suspend fun <T> awaitState(block: suspend () -> T): T = withContext(Dispatchers.Default) { withTimeout(10_000) { block() } }

    @Test fun groupsInOrderAndDropsEmptyOnes() {
        val s = MyTasksBuilder.build(data.home, data.mine, data.people, MyTasksFilter(), localDay = "2026-11-23")
        assertEquals(listOf("overdue", "today", "soon", "later", "none"), s.groups.map { it.id })
        assertEquals(listOf("Overdue", "Today", "Next 7 days", "Later", "No due date"), s.groups.map { it.title })
        assertTrue(s.groups.first { it.id == "none" }.tasks.all { it.row.dueDate == null })
        assertTrue(s.groups.first { it.id == "later" }.tasks.all { it.row.dueDate != null })
        assertEquals("Assigned to you across 3 boards", s.boardsLine)
    }

    @Test fun filtersByBoardAndPriority() {
        val board = MyTasksBuilder.build(data.home, data.mine, data.people, MyTasksFilter(board = "b_website"), localDay = "2026-11-23")
        assertTrue(board.groups.flatMap { it.tasks }.all { it.boardId == "b_website" })
        assertEquals("Assigned to you on 1 board", board.boardsLine)
        val urgent = MyTasksBuilder.build(data.home, data.mine, data.people, MyTasksFilter(priority = "urgent"), localDay = "2026-11-23")
        assertEquals(listOf("Write the launch brief"), urgent.groups.flatMap { it.tasks }.map { it.row.title })
        val none = MyTasksBuilder.build(data.home, data.mine, data.people, MyTasksFilter(priority = "low", board = "b_operations"), localDay = "2026-11-23")
        assertTrue(none.empty)
        assertTrue(none.filtered)
        // A board that no longer exists stops filtering.
        val gone = MyTasksBuilder.build(data.home, data.mine, data.people, MyTasksFilter(board = "b_gone"), localDay = "2026-11-23")
        assertEquals("", gone.filter.board)
        assertTrue(gone.groups.isNotEmpty())
    }

    @Test fun sortsByPriorityWithinAGroup() {
        val s = MyTasksBuilder.build(data.home, data.mine, data.people, MyTasksFilter(sort = MyTasksSort.Priority), localDay = "2026-11-23")
        val today = s.groups.first { it.id == "today" }.tasks.map { it.row.priority }
        assertEquals(listOf("urgent", "medium", "none"), today)
    }

    @Test fun viewModelCompletesIntoCompletedToday() = runTest {
        val vm = MyTasksViewModel(g.home, g.boards, g.refresher, g.quick, MyTasksPrefs(ApplicationProvider.getApplicationContext()))
        val s = awaitState { vm.state.first { it.loaded } }
        val task = s.groups.first { it.id == "today" }.tasks.first()
        vm.setDone(task, true)
        val after = awaitState { vm.state.first { st -> st.completed.any { it.id == task.id } } }
        assertTrue(after.groups.flatMap { it.tasks }.none { it.id == task.id })
        assertTrue(after.completed.first { it.id == task.id }.row.done)
    }

    @Test fun viewModelKeepsFilters() = runTest {
        val prefs = MyTasksPrefs(ApplicationProvider.getApplicationContext())
        val vm = MyTasksViewModel(g.home, g.boards, g.refresher, g.quick, prefs)
        awaitState { vm.state.first { it.loaded } }
        vm.setFilter(MyTasksFilter(priority = "high"))
        val s = awaitState { vm.state.first { it.filter.priority == "high" } }
        assertTrue(s.groups.flatMap { it.tasks }.all { it.row.priority == "high" })
        // A new screen reads the saved filter.
        assertEquals("high", MyTasksPrefs(ApplicationProvider.getApplicationContext()).filter.value.priority)
        vm.clearFilters()
        awaitState { vm.state.first { !it.filtered } }
    }
}
