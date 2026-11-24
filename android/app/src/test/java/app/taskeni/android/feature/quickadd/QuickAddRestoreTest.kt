package app.taskeni.android.feature.quickadd

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.testing.Windows
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** Quick add keeps what was typed when the activity is recreated (rotation, folding, resizing). */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class QuickAddRestoreTest {
    @get:Rule val compose = createComposeRule()

    /** Stands in for the view model, which outlives the recreated composition. */
    private class Holder : QuickAddActions {
        var state by mutableStateOf(QuickAddUiState(boardId = "b_mkt"))
        var opened = 0
        fun open(text: String) {
            opened++
            state = state.copy(line = TextFieldValue(text, TextRange(text.length)))
        }
        override fun onText(value: TextFieldValue) { state = state.copy(line = value) }
    }

    @Test fun typedTextSurvivesRecreation() {
        val vm = Holder()
        val restore = StateRestorationTester(compose)
        restore.setContent {
            TaskeniTheme {
                // A shared link opened Quick add with this text.
                ApplyOnce("shared") { vm.open("https://example.com/brief") }
                QuickAddContent(vm.state, vm, onClose = {}, autoFocus = false)
            }
        }
        compose.waitForIdle()
        compose.onNodeWithContentDescription("New task").performTextInput(" fri 3pm")
        restore.emulateSavedInstanceStateRestore()
        compose.waitForIdle()
        // The request isn't applied again over what was typed.
        assertEquals(1, vm.opened)
        compose.onNodeWithText("https://example.com/brief fri 3pm", substring = true).assertExists()
    }
}
