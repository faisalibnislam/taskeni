package app.taskeni.android.feature.task

import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.model.BoardList
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** The task page's view model over the real repositories and the demo backend. */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36])
class TaskViewModelTest {
    private lateinit var stack: DemoStack
    private lateinit var vm: TaskViewModel

    @Before fun setUp() {
        Dispatchers.setMain(Dispatchers.Default)
        stack = DemoStack()
        vm = TaskViewModel("t3", stack.page, stack.messages)
    }

    @After fun tearDown() {
        // Stop the view model's work before handing Main back, so nothing reads it mid-swap.
        vm.viewModelScope.cancel()
        Thread.sleep(200)
        Dispatchers.resetMain()
    }

    private fun until(predicate: (TaskUiState) -> Boolean): TaskUiState = runBlocking {
        withTimeout(5_000) { vm.state.first(predicate) }
    }

    private fun waitFor(condition: () -> Boolean) = runBlocking {
        withTimeout(5_000) { while (!condition()) delay(20) }
    }

    @Test fun loadsTheTaskAndItsBoard() {
        val s = until { it.detail != null && it.lists.isNotEmpty() && !it.refreshing }
        assertEquals("TSK-12", s.detail!!.key)
        assertEquals("Write the launch brief", s.detail!!.title)
        assertEquals(listOf("To do", "In progress", "Review", "Done"), s.lists.map { it.name })
        assertEquals("l_m4", s.completionListId)
        assertTrue(s.people.any { it.name == "Marco Ruiz" })
        assertEquals(2 to 4, s.checklistDone to s.checklistTotal)
        assertEquals("u_priya", s.myId)
        assertEquals(1, s.entries.size)
    }

    @Test fun unknownTaskIsNotFound() {
        vm = TaskViewModel("TSK-999", stack.page, stack.messages)
        val s = until { it.error != null }
        assertTrue(s.error!!.notFound)
        assertNull(s.detail)
    }

    @Test fun editsApplyAtOnceAndReachTheBackend() {
        until { it.detail != null && it.lists.isNotEmpty() }
        vm.setTitle("  Write the launch brief v2 ")
        until { it.detail?.title == "Write the launch brief v2" }
        vm.setPriority("low")
        until { it.detail?.priority == "low" }
        vm.setDue(null, "10:30")
        val s = until { it.detail?.dueTime == "10:30" }
        assertEquals(s.today, s.detail!!.dueDate)
        vm.setStart("2026-12-01")
        until { it.detail?.startDate == "2026-12-01" }
        vm.setAssignees(setOf("u_dana"))
        until { it.detail?.people?.map { p -> p.id } == listOf("u_dana") }
        vm.setLabels(setOf("lb_design", "lb_copy"))
        until { it.detail?.labelTags?.map { l -> l.name }?.toSet() == setOf("Design", "Copy") }
        vm.setDescription("New **plan**")
        until { it.detail?.description == "New **plan**" }
        runBlocking { delay(300) }
        val server = runBlocking { stack.demo.task("t3") }
        assertEquals("Write the launch brief v2", server.title)
        assertEquals("low", server.priority)
        assertEquals(listOf("Dana Fisk"), server.people.map { it.name })
        assertEquals("New **plan**", server.description)
    }

    @Test fun moveAndCompleteSayWhatHappened() {
        until { it.detail != null && it.lists.isNotEmpty() }
        vm.moveTo(BoardList("l_m3", "Review"))
        until { it.detail?.list == "Review" }
        waitFor { "Moved to Review" in stack.texts() }
        vm.setDone(true)
        until { it.detail?.done == true }
        waitFor { "Completed TSK-12" in stack.texts() }
    }

    @Test fun checklistAddToggleRenameDelete() {
        until { it.detail != null }
        vm.addItem("Share with the team", "cl3")
        val added = until { s -> s.detail!!.checklists[0].items.any { it.text == "Share with the team" && !it.id.startsWith("tmp_") } }
        assertEquals(5, added.checklistTotal)
        val item = added.detail!!.checklists[0].items.first { it.text == "Channel plan" }
        vm.toggleItem(item)
        until { s -> s.detail!!.checklists[0].items.first { it.id == item.id }.done }
        vm.renameItem(item, "Channel plan, final")
        until { s -> s.detail!!.checklists[0].items.any { it.text == "Channel plan, final" } }
        vm.deleteItem(item)
        until { s -> s.detail!!.checklists[0].items.none { it.id == item.id } }
        waitFor { "Item deleted" in stack.texts() }
    }

    @Test fun commentsAndLikes() {
        until { it.detail != null }
        vm.sendComment("@Marco looks good") { error("should send") }
        until { s -> s.detail!!.comments.any { it.body == "@Marco looks good" && !it.id.startsWith("tmp_") } }
        val marco = until { it.detail != null }.detail!!.comments.first { it.id == "c31" }
        vm.like(marco)
        val liked = until { s -> s.detail!!.comments.first { it.id == "c31" }.liked }
        assertEquals(2, liked.detail!!.comments.first { it.id == "c31" }.likes)
    }

    @Test fun timerStartsStopsAndLogs() {
        until { it.detail != null && it.myId != null }
        vm.toggleTimer()
        val running = until { it.myTimerStartedAt != null && !it.timerBusy }
        assertNotNull(running.detail!!.timer)
        vm.toggleTimer()
        val stopped = until { it.myTimerStartedAt == null && it.entries.size == 2 && !it.timerBusy }
        assertEquals(46, stopped.detail!!.trackedMinutes)
        assertTrue(stopped.detail!!.activity.any { it.text == "logged 1m" })
        waitFor { "1m logged" in stack.texts() }
        assertTrue(vm.logTime("1h 30m"))
        until { it.entries.size == 3 && it.detail!!.trackedMinutes == 136 }
        assertEquals(false, vm.logTime("soon"))
        waitFor { "Enter a duration such as 45m or 1h 30m" in stack.texts() }
        val mine = until { it.entries.size == 3 }.entries.first { it.log.minutes == 90 }.log
        vm.removeEntry(mine)
        until { it.entries.size == 2 && it.detail!!.trackedMinutes == 46 }
    }

    @Test fun estimateIsKeptByTheBackend() {
        until { it.detail != null }
        vm.setEstimate("3h")
        until { it.detail?.estimateMinutes == 180 }
        waitFor { runBlocking { stack.demo.task("t3").estimateMinutes } == 180 }
        vm.refresh()
        runBlocking { delay(300) }
        assertEquals(180, until { !it.refreshing && it.detail != null }.detail!!.estimateMinutes)
        vm.setEstimate("")
        until { it.detail?.estimateMinutes == null }
    }

    @Test fun reminders() {
        until { it.detail != null }
        val at = System.currentTimeMillis() + 3_600_000
        vm.remind(at)
        val s = until { it.reminder != null }
        assertEquals(at.toDouble(), s.reminder!!.at, 0.0)
        vm.cancelReminder()
        until { it.reminder == null }
    }
}
