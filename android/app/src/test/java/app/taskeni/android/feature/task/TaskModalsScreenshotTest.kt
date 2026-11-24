package app.taskeni.android.feature.task

import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.model.Reminder
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureModal
import app.taskeni.android.testing.InlineModals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Every picker, editor and confirmation on the task page, over the page, at phone and tablet sizes
 * (`./gradlew :app:recordRoborazziDebug --tests '*TaskModalsScreenshotTest*'`).
 */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class TaskModalsScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(sheet: TaskSheet, form: String, appearance: Appearance = Appearance.Light, then: () -> Unit = {}) {
        val state = TaskFixtures.state(reminder = if (sheet == TaskSheet.Remind) Reminder("r1", "t3", System.currentTimeMillis() + 3_600_000.0) else null)
        val typing = sheet == TaskSheet.Log || sheet == TaskSheet.Estimate || sheet == TaskSheet.Description
        compose.setContent {
            Frame(appearance) {
                TaskContent(state, TaskActions.Preview, onBack = {}, onOpenTask = {}, onOpenBoard = { _, _ -> }, besideList = form != "phone")
                if (typing) InlineModals { TaskSheets(sheet, state, state.detail!!, TaskActions.Preview, onClose = {}, onSheet = {}) }
                else TaskSheets(sheet, state, state.detail!!, TaskActions.Preview, onClose = {}, onSheet = {})
            }
        }
        compose.waitForIdle()
        then()
        compose.captureModal("task/${sheet.name.lowercase()}-$form-${appearance.wire}")
    }

    @Test fun people() = shot(TaskSheet.People, "phone")
    @Test fun peopleDark() = shot(TaskSheet.People, "phone", Appearance.Dark)
    @Test fun labels() = shot(TaskSheet.Labels, "phone")
    @Test fun due() = shot(TaskSheet.Due, "phone")
    @Test fun dueDark() = shot(TaskSheet.Due, "phone", Appearance.Dark)
    @Test fun dueTime() = shot(TaskSheet.DueTime, "phone")
    @Test fun start() = shot(TaskSheet.Start, "phone")
    @Test fun description() = shot(TaskSheet.Description, "phone")
    @Test fun descriptionDark() = shot(TaskSheet.Description, "phone", Appearance.Dark)
    @Test fun move() = shot(TaskSheet.Move, "phone")
    @Test fun remind() = shot(TaskSheet.Remind, "phone")
    @Test fun remindDark() = shot(TaskSheet.Remind, "phone", Appearance.Dark)
    @Test fun remindPickDate() = shot(TaskSheet.RemindPick, "phone")
    @Test fun remindPickTime() = shot(TaskSheet.RemindPick, "phone-time") { compose.onNodeWithText("Next").performClick(); compose.waitForIdle() }
    @Test fun log() = shot(TaskSheet.Log, "phone")
    @Test fun estimate() = shot(TaskSheet.Estimate, "phone")
    @Test fun estimateDark() = shot(TaskSheet.Estimate, "phone", Appearance.Dark)

    @Config(qualifiers = Windows.TABLET) @Test fun peopleTablet() = shot(TaskSheet.People, "tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun labelsTablet() = shot(TaskSheet.Labels, "tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun dueTablet() = shot(TaskSheet.Due, "tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun dueTimeTablet() = shot(TaskSheet.DueTime, "tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun descriptionTablet() = shot(TaskSheet.Description, "tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun descriptionTabletDark() = shot(TaskSheet.Description, "tablet", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun moveTablet() = shot(TaskSheet.Move, "tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun remindTablet() = shot(TaskSheet.Remind, "tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun logTablet() = shot(TaskSheet.Log, "tablet")
    @Config(qualifiers = Windows.DESKTOP) @Test fun peopleDesktop() = shot(TaskSheet.People, "desktop")

    /** "Delete this time entry?" from the Time card. */
    @Test fun deleteTimeEntry() {
        compose.setContent { Frame(Appearance.Light) { TaskContent(TaskFixtures.state(), TaskActions.Preview, onBack = {}, onOpenTask = {}, onOpenBoard = { _, _ -> }) } }
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Start timer"))
        compose.onAllNodesWithContentDescription("entry", substring = true).onFirst().performClick()
        compose.captureModal("task/delete-entry-phone-light")
    }
}
