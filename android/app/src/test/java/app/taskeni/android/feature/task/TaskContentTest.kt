package app.taskeni.android.feature.task

import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.withKeyDown
import androidx.compose.ui.input.key.Key
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.data.DemoApi
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.model.Reminder
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.model.TaskTimer
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Fixtures from the demo workspace, so pages look like the app in demo mode. */
internal object TaskFixtures {
    private val demo = DemoApi()
    val detail: TaskDetail = runBlocking { demo.task("t3") }
    val board = runBlocking { demo.board("b_marketing") }
    val today: String = runBlocking { demo.home().today }

    fun state(d: TaskDetail = detail, reminder: Reminder? = null, running: Double? = null) = TaskUiState(
        taskId = "t3", today = today, detail = d, lists = board.lists, completionListId = board.completionListId,
        labels = board.labels, people = board.people, boardIcon = board.icon, boardColorHex = board.colorHex,
        myId = DemoApi.ME, reminder = reminder, myTimerStartedAt = running,
        entries = d.timeLogs.sortedByDescending { it.at }.map { TimeEntryRow(it, TimeText.format(it.minutes)) },
        checklistDone = d.checklists.sumOf { c -> c.items.count { it.done } }, checklistTotal = d.checklists.sumOf { it.items.size },
    )
}

private class Recorder : TaskActions {
    val calls = mutableListOf<String>()
    override fun toggleTimer() { calls += "timer" }
    override fun setDone(done: Boolean) { calls += "done:$done" }
    override fun sendComment(body: String, onFailed: (String) -> Unit) { calls += "comment:$body" }
    override fun addItem(text: String, checklistId: String?) { calls += "item:$text:$checklistId" }
    override fun setPriority(priority: String) { calls += "priority:$priority" }
}

@OptIn(ExperimentalTestApi::class)
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class TaskContentTest {
    @get:Rule val compose = createComposeRule()

    private fun show(state: TaskUiState, actions: TaskActions = TaskActions.Preview, appearance: Appearance = Appearance.Light, besideList: Boolean = false) {
        compose.setContent { Frame(appearance) { TaskContent(state, actions, onBack = {}, onOpenTask = {}, onOpenBoard = { _, _ -> }, besideList = besideList) } }
    }

    @Test fun phoneLight() {
        show(TaskFixtures.state())
        compose.onNodeWithText("TSK-12").assertIsDisplayed()
        compose.onNodeWithContentDescription("Assignees, Priya Shah, Marco Ruiz").assertExists()
        compose.captureScreen("task/task-phone-light")
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Comments"))
        compose.captureScreen("task/task-phone-light-2")
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("History"))
        compose.captureScreen("task/task-phone-light-3")
    }

    @Test fun phoneDark() {
        show(TaskFixtures.state(reminder = Reminder("r1", "t3", System.currentTimeMillis() + 3_600_000.0)), appearance = Appearance.Dark)
        compose.captureScreen("task/task-phone-dark")
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Comments"))
        compose.captureScreen("task/task-phone-dark-2")
    }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletLight() {
        show(TaskFixtures.state(), besideList = true)
        // The detail pane beside a list has no back or close button; Close task is in the menu.
        compose.onNodeWithContentDescription("Close task").assertDoesNotExist()
        compose.onNodeWithContentDescription("Back").assertDoesNotExist()
        compose.captureScreen("task/task-tablet-light")
        compose.onNodeWithContentDescription("More").performClick()
        compose.onNodeWithText("Close task").assertExists()
    }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletDarkTimerRunning() {
        val d = TaskFixtures.detail.copy(timer = TaskTimer(DemoApi.ME, System.currentTimeMillis() - 65_000.0))
        show(TaskFixtures.state(d, running = d.timer!!.startedAt), appearance = Appearance.Dark, besideList = true)
        compose.onNodeWithContentDescription("Stop timer and log the time").assertExists()
        compose.captureScreen("task/task-tablet-dark")
    }

    /** Unfolded, the task is full screen (medium width: no second pane), so it keeps Back. */
    @Config(qualifiers = app.taskeni.android.feature.board.FOLDABLE_WINDOW)
    @Test fun foldableLight() {
        show(TaskFixtures.state())
        compose.onNodeWithContentDescription("Back").assertExists()
        compose.captureScreen("task/task-foldable-light")
    }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopPaneLight() {
        show(TaskFixtures.state(), besideList = true)
        compose.captureScreen("task/task-desktop-light")
    }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopFullDark() {
        show(TaskFixtures.state(), appearance = Appearance.Dark)
        compose.captureScreen("task/task-desktop-dark")
    }

    @Config(qualifiers = "${Windows.PHONE}")
    @Test fun largeFont() {
        compose.setContent {
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(androidx.compose.ui.platform.LocalDensity.current.density, 2f),
            ) { Frame(Appearance.Light) { TaskContent(TaskFixtures.state(), TaskActions.Preview, {}, {}, { _, _ -> }) } }
        }
        compose.captureScreen("task/task-phone-font200")
    }

    @Test fun loadingAndNotFound() {
        var state by androidx.compose.runtime.mutableStateOf(TaskUiState("TSK-99", TaskFixtures.today))
        compose.setContent { Frame(Appearance.Light) { TaskContent(state, TaskActions.Preview, {}, {}, { _, _ -> }) } }
        compose.onNodeWithContentDescription("Loading task").assertExists()
        compose.captureScreen("task/task-loading")
        state = state.copy(error = TaskLoadError(true, "It may have been deleted, or you no longer have access to it."))
        compose.onNodeWithText("Couldn't open this task").assertIsDisplayed()
        compose.onNodeWithText("Try again").assertIsDisplayed()
        compose.captureScreen("task/task-not-found")
    }

    @Test fun actionsReachTheViewModel() {
        val r = Recorder()
        show(TaskFixtures.state(), r)
        compose.onNodeWithContentDescription("Done: Write the launch brief").performClick()
        compose.onNodeWithContentDescription("Comment").performTextInput("Ship it")
        compose.onNodeWithContentDescription("Comment").performKeyInput { withKeyDown(Key.CtrlLeft) { pressKey(Key.Enter) } }
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Start timer"))
        compose.onNodeWithText("Start timer").performClick()
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Add an item"))
        compose.onNodeWithContentDescription("Add an item").performTextInput("Book the room")
        compose.onNodeWithContentDescription("Add an item").performKeyInput { pressKey(Key.Enter) }
        compose.runOnIdle {
            assertEquals(listOf("done:true", "comment:Ship it", "timer", "item:Book the room:cl3"), r.calls)
        }
    }

    @Test fun mentionSuggestions() {
        show(TaskFixtures.state())
        compose.onNodeWithContentDescription("Comment").performTextInput("Thanks @da")
        compose.onNodeWithContentDescription("Mention Dana Fisk").performClick()
        compose.onNodeWithText("Thanks @Dana ").assertExists()
    }

    @Config(qualifiers = Windows.TABLET)
    @Test fun placeholder() {
        compose.setContent { Frame(Appearance.Light) { TaskPlaceholder() } }
        compose.onNodeWithText("Pick a task to see it here").assertIsDisplayed()
        compose.captureScreen("task/placeholder-tablet-light")
    }

    @Config(qualifiers = Windows.TABLET)
    @Test fun placeholderDark() {
        compose.setContent { Frame(Appearance.Dark) { TaskPlaceholder() } }
        compose.captureScreen("task/placeholder-tablet-dark")
    }

    @Test fun mentionHelpers() {
        val v = androidx.compose.ui.text.input.TextFieldValue("Hi @ma", androidx.compose.ui.text.TextRange(6))
        assertEquals("ma", mentionQuery(v))
        val people = TaskFixtures.board.people
        assertEquals(listOf("Marco Ruiz"), mentionMatches(people, "ma", DemoApi.ME).map { it.name })
        assertEquals("Hi @Marco ", insertMention(v, people.first { it.name == "Marco Ruiz" }).text)
        assertTrue(mentionQuery(androidx.compose.ui.text.input.TextFieldValue("mail a@b", androidx.compose.ui.text.TextRange(8))) == null)
    }
}

@Composable
internal fun Frame(appearance: Appearance, content: @Composable () -> Unit) {
    TaskeniTheme(appearance) {
        Surface(Modifier.fillMaxSize(), color = TaskeniTheme.colors.page) { content() }
    }
}
