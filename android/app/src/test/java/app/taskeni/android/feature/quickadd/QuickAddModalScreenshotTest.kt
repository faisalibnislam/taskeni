package app.taskeni.android.feature.quickadd

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.data.DemoApi
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.domain.QuickAdd
import app.taskeni.android.domain.QuickAddContext
import app.taskeni.android.domain.QuickAddLabel
import app.taskeni.android.domain.QuickAddMember
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureModal
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Quick add in its real container: the sheet on phones, the dialog on wide windows. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class QuickAddModalScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private val demo = DemoApi()
    private val boards = runBlocking { demo.boards().boards }.let { b -> b.filter { it.starred } + b.filter { !it.starred } }
    private val marketing = runBlocking { demo.board("b_marketing") }
    private val today = runBlocking { demo.home().today }

    private fun state(text: String = "Write brief fri 3pm !high #Launch @Marco"): QuickAddUiState {
        val ctx = QuickAddContext(today, marketing.people.map { QuickAddMember(it.id, it.name) }, marketing.labels.map { QuickAddLabel(it.id, it.name) })
        return QuickAddUiState(
            line = TextFieldValue(text, TextRange(text.length)),
            boards = boards, boardId = "b_marketing", listId = "l_m2",
            parsed = if (text.isBlank()) null else QuickAdd.parse(text, ctx),
            today = today,
        )
    }

    private fun shot(form: String, appearance: Appearance = Appearance.Light) {
        compose.setContent {
            TaskeniTheme(appearance) {
                Surface(Modifier.fillMaxSize(), color = TaskeniTheme.colors.page) {}
                QuickAddModal(state(), QuickAddActions.Preview, onDismiss = {}, autoFocus = false)
            }
        }
        compose.captureModal("quickadd/quick-add-$form-${appearance.wire}")
    }

    @Test fun phone() = shot("phone")
    @Test fun phoneDark() = shot("phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun tablet() = shot("tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun tabletDark() = shot("tablet", Appearance.Dark)
    @Config(qualifiers = Windows.DESKTOP) @Test fun desktop() = shot("desktop")
}
