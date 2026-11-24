package app.taskeni.android.feature.board

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureModal
import app.taskeni.android.testing.InlineModals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The board's one-field dialogs (new list, rename list, a task on a calendar day), over the board. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class BoardModalsScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(name: String, appearance: Appearance = Appearance.Light, initial: String = "", title: String = "New list", label: String = "List name", confirm: String = "Add list") {
        compose.setContent {
            TestHost(appearance) {
                BoardContent(BoardFixtures.state(BoardView.Board), NoBoardActions)
                InlineModals { NameDialog(title, label, confirm, initial = initial, onDismiss = {}) {} }
            }
        }
        compose.captureModal("board/$name-${appearance.wire}")
    }

    @Test fun newListPhone() = shot("new-list-phone")
    @Test fun newListPhoneDark() = shot("new-list-phone", Appearance.Dark)
    @Test fun renamePhone() = shot("rename-list-phone", initial = "Doing", title = "Rename list", confirm = "Rename")
    @Test fun calendarDayPhone() = shot("calendar-day-phone", title = "New task on Tuesday, November 24", label = "Task name", confirm = "Add")
    @Config(qualifiers = Windows.TABLET) @Test fun newListTablet() = shot("new-list-tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun renameTabletDark() = shot("rename-list-tablet", Appearance.Dark, initial = "Doing", title = "Rename list", confirm = "Rename")
}
