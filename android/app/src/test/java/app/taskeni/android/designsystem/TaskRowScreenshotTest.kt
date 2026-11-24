package app.taskeni.android.designsystem

import androidx.compose.foundation.layout.Column
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.assertIsDisplayed
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.Person
import app.taskeni.android.testing.captureScreen
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w411dp-h891dp-xxhdpi")
class TaskRowScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private val today = "2026-11-23"
    private val row = TaskRowData(
        id = "t3", key = "TSK-12", title = "Write the launch brief", done = false, priority = "urgent",
        dueDate = today, dueTime = "15:00", detail = "TSK-12 · Marketing",
        labels = listOf(LabelTag("l", "Launch", "melon")),
        people = listOf(Person("u1", "Priya Shah", "teal"), Person("u2", "Marco Ruiz", "blue")),
        checklist = 2 to 4,
    )

    @Test fun rowsLight() = rows(Appearance.Light)

    @Test fun rowsDark() = rows(Appearance.Dark)

    private fun rows(appearance: Appearance) {
        run {
            compose.setContent {
                TaskeniTheme(appearance) {
                    Column {
                        TaskRow(row, today, onClick = {}, onToggleDone = {})
                        TaskRow(row.copy(id = "t4", title = "Send October invoices", dueDate = "2026-11-21", priority = "high", people = emptyList(), labels = emptyList(), checklist = null), today, onClick = {}, onToggleDone = {})
                        TaskRow(row.copy(id = "t5", done = true, title = "Final pricing decision"), today, onClick = {}, onToggleDone = {})
                    }
                }
            }
            compose.onNodeWithText("Write the launch brief").assertIsDisplayed()
            compose.captureScreen("designsystem/task-rows-${appearance.wire}")
        }
    }
}
