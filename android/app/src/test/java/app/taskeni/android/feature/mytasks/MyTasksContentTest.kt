package app.taskeni.android.feature.mytasks

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.test.withKeyDown
import app.taskeni.android.feature.home.FormFactors
import app.taskeni.android.feature.home.useKeyboard
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.unit.Density
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.feature.home.DemoFixtures
import app.taskeni.android.feature.home.FakeNavigator
import app.taskeni.android.feature.home.TaskCommands
import app.taskeni.android.feature.home.WorkTask
import app.taskeni.android.shell.AccountInfo
import app.taskeni.android.shell.LocalAccount
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class MyTasksContentTest {
    @get:Rule val compose = createComposeRule()

    private val data = DemoFixtures.load()
    // One task checked off here today, so "Completed today" has something in it.
    private val home = data.home.copy(dueToday = data.home.dueToday.map { if (it.id == "t5") it.copy(done = true) else it })
    private val loaded = MyTasksBuilder.build(home, data.mine, data.people, MyTasksFilter(), localDay = "2026-11-23")

    private fun show(
        state: MyTasksUiState,
        appearance: Appearance = Appearance.Light,
        actions: MyTasksActions = MyTasksActions(),
        fontScale: Float? = null,
        completedExpanded: Boolean = false,
    ) {
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(
                LocalNavigator provides FakeNavigator(),
                LocalAccount provides AccountInfo(data.home.me, "Taskeni Team", demo = true),
                LocalDensity provides (fontScale?.let { Density(density.density, it) } ?: density),
            ) {
                TaskeniTheme(appearance) { MyTasksContent(state, actions, completedExpanded = completedExpanded) }
            }
        }
    }

    @Test fun rowsOpenAndCheckOff() {
        var opened: WorkTask? = null
        var done: Pair<String, Boolean>? = null
        show(loaded, actions = MyTasksActions(tasks = TaskCommands(open = { opened = it }, setDone = { t, d -> done = t.id to d })))
        compose.onNodeWithText("Send October invoices").assertIsDisplayed().performClick()
        assertEquals("t1", opened?.id)
        compose.onNodeWithContentDescription("Done: Send October invoices").performClick()
        assertEquals("t1" to true, done)
    }

    @Test fun completedTodayExpands() {
        show(loaded)
        val list = compose.onNode(hasScrollAction())
        list.performScrollToNode(hasText("Completed today"))
        compose.onNodeWithText("Completed today").performClick()
        list.performScrollToNode(hasText("Approve homepage hero, round two"))
        compose.onNodeWithText("Approve homepage hero, round two").assertIsDisplayed()
    }

    @Test fun filteredEmptyOffersClear() {
        var cleared = 0
        val empty = MyTasksBuilder.build(home, data.mine, data.people, MyTasksFilter(board = "b_operations", priority = "low"), localDay = "2026-11-23")
        show(empty, actions = MyTasksActions(clearFilters = { cleared++ }))
        compose.onNodeWithText("No tasks match").assertIsDisplayed()
        // The chip in the filter bar and the button under the message both clear.
        compose.onAllNodes(hasText("Clear filters"))[1].performClick()
        assertEquals(1, cleared)
    }

    @Test fun phoneLight() { show(loaded); compose.captureScreen("mytasks/phone-light") }

    @Test fun phoneDark() { show(loaded, Appearance.Dark); compose.captureScreen("mytasks/phone-dark") }

    @Config(qualifiers = "w411dp-h2400dp-xxhdpi")
    @Test fun phoneAll() { show(loaded, completedExpanded = true); compose.captureScreen("mytasks/phone-all") }

    @Config(qualifiers = "w411dp-h2600dp-xxhdpi")
    @Test fun phoneLargeText() { show(loaded, fontScale = 2f); compose.captureScreen("mytasks/phone-font-200") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletLight() { show(loaded); compose.captureScreen("mytasks/tablet-light") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletDark() { show(loaded, Appearance.Dark); compose.captureScreen("mytasks/tablet-dark") }

    @Test fun phoneEmpty() {
        val nothing = MyTasksBuilder.build(home.copy(overdue = emptyList(), dueToday = emptyList(), upcoming = emptyList(), later = emptyList()), null, data.people, MyTasksFilter(), localDay = "2026-11-23")
        show(nothing)
        compose.onNodeWithText("Nothing assigned to you").assertIsDisplayed()
        compose.captureScreen("mytasks/phone-empty")
    }

    @Test fun phoneLoading() { show(MyTasksUiState()); compose.captureScreen("mytasks/phone-loading") }

    @Config(qualifiers = FormFactors.FOLDABLE)
    @Test fun foldableLight() { show(loaded); compose.captureScreen("mytasks/foldable-light") }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopLight() { show(loaded); compose.captureScreen("mytasks/desktop-light") }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopDark() { show(loaded, Appearance.Dark); compose.captureScreen("mytasks/desktop-dark") }

    @Config(qualifiers = FormFactors.PHONE_LANDSCAPE)
    @Test fun phoneLandscape() { show(loaded); compose.captureScreen("mytasks/phone-landscape") }

    /** Scrolled to the end on a phone: the last row clears the New task button. */
    @Test fun phoneEndClearsTheFab() {
        show(loaded, completedExpanded = true)
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Approve homepage hero, round two"))
        repeat(3) { compose.onNode(hasScrollAction()).performTouchInput { swipeUp() } }
        compose.captureScreen("mytasks/phone-end")
    }

    // ---- Adaptive behaviour ----

    @Test fun completedSectionStaysOpenAcrossRecreation() {
        val restore = StateRestorationTester(compose)
        restore.setContent {
            CompositionLocalProvider(LocalNavigator provides FakeNavigator(), LocalAccount provides AccountInfo(data.home.me, "Taskeni Team", demo = true)) {
                TaskeniTheme(Appearance.Light) { MyTasksContent(loaded, MyTasksActions()) }
            }
        }
        val list = compose.onNode(hasScrollAction())
        list.performScrollToNode(hasText("Completed today"))
        compose.onNodeWithText("Completed today").performClick()
        restore.emulateSavedInstanceStateRestore()
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Approve homepage hero, round two"))
        compose.onNodeWithText("Approve homepage hero, round two").assertIsDisplayed()
    }

    @OptIn(ExperimentalTestApi::class)
    @Test fun f5AndCtrlRRefresh() {
        var refreshed = 0
        show(loaded, actions = MyTasksActions(refresh = { refreshed++ }))
        val row = compose.onNodeWithText("Send October invoices")
        compose.useKeyboard()
        row.performSemanticsAction(SemanticsActions.RequestFocus)
        row.performKeyInput { pressKey(Key.F5) }
        row.performKeyInput { withKeyDown(Key.CtrlLeft) { pressKey(Key.R) } }
        assertEquals(2, refreshed)
    }
}
