package app.taskeni.android.feature.quickadd

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Surface
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.withKeyDown
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.data.DemoApi
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.domain.QuickAdd
import app.taskeni.android.domain.QuickAddContext
import app.taskeni.android.domain.QuickAddLabel
import app.taskeni.android.domain.QuickAddMember
import app.taskeni.android.domain.QuickAddPriority
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(ExperimentalTestApi::class)
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class QuickAddContentTest {
    @get:Rule val compose = createComposeRule()

    private val demo = DemoApi()
    private val boards = runBlocking { demo.boards().boards }.let { b -> b.filter { it.starred } + b.filter { !it.starred } }
    private val marketing = runBlocking { demo.board("b_marketing") }
    private val today = runBlocking { demo.home().today }

    private fun state(text: String = "Write brief fri 3pm !high #Launch @Marco", keep: Boolean = false, online: Boolean = true): QuickAddUiState {
        val ctx = QuickAddContext(today, marketing.people.map { QuickAddMember(it.id, it.name) }, marketing.labels.map { QuickAddLabel(it.id, it.name) })
        return QuickAddUiState(
            line = TextFieldValue(text, TextRange(text.length)),
            boards = boards, boardId = "b_marketing", listId = "l_m2",
            parsed = if (text.isBlank()) null else QuickAdd.parse(text, ctx),
            keepAdding = keep, online = online, today = today,
        )
    }

    private class Recorder : QuickAddActions {
        val calls = mutableListOf<String>()
        override fun create(onOpen: (String) -> Unit) { calls += "create" }
        override fun pickDue(due: QuickDue?) { calls += "due:$due" }
        override fun pickPriority(priority: QuickAddPriority?) { calls += "priority:$priority" }
        override fun setKeepAdding(on: Boolean) { calls += "keep:$on" }
    }

    /** As the sheet shows it on a phone. */
    private fun phone(state: QuickAddUiState, appearance: Appearance, actions: QuickAddActions = QuickAddActions.Preview) {
        compose.setContent {
            TaskeniTheme(appearance) {
                Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.32f)), contentAlignment = Alignment.BottomCenter) {
                    Surface(Modifier.fillMaxWidth().padding(top = 48.dp), shape = androidx.compose.foundation.shape.RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
                        color = TaskeniTheme.colors.surface) {
                        QuickAddContent(state, actions, onClose = {}, modifier = Modifier.padding(top = 20.dp), autoFocus = false)
                    }
                }
            }
        }
    }

    /** As the centred panel shows on a tablet. */
    private fun tablet(state: QuickAddUiState, appearance: Appearance) {
        compose.setContent {
            TaskeniTheme(appearance) {
                Box(Modifier.fillMaxSize().background(TaskeniTheme.colors.page), contentAlignment = Alignment.Center) {
                    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.32f)))
                    QuickAddPanel(state, QuickAddActions.Preview, onClose = {}, modifier = Modifier.padding(24.dp).widthIn(max = 560.dp).fillMaxWidth(), autoFocus = false)
                }
            }
        }
    }

    @Test fun phoneLight() {
        phone(state(), Appearance.Light)
        compose.onNodeWithContentDescription("Due Fri", substring = true).assertExists()
        compose.onNodeWithContentDescription("Priority High").assertExists()
        compose.onNodeWithContentDescription("Label Launch").assertExists()
        compose.onNodeWithContentDescription("Assign to Marco Ruiz").assertExists()
        compose.onNodeWithContentDescription("Board, Marketing").assertExists()
        compose.onNodeWithContentDescription("List, In progress").assertExists()
        compose.captureScreen("quickadd/quickadd-phone-light")
    }

    @Test fun phoneDarkOffline() {
        phone(state(keep = true, online = false).copy(added = "Added TSK-41"), Appearance.Dark)
        compose.onNodeWithText("Offline").assertIsDisplayed()
        compose.captureScreen("quickadd/quickadd-phone-dark")
    }

    @Test fun emptyShowsTheHintAndCantCreate() {
        phone(state(""), Appearance.Light)
        compose.onNodeWithText("Add details as you type", substring = true).assertIsDisplayed()
        compose.onNodeWithContentDescription("Create task").assertIsNotEnabled()
        compose.captureScreen("quickadd/quickadd-phone-empty")
    }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletLight() {
        tablet(state(), Appearance.Light)
        compose.captureScreen("quickadd/quickadd-tablet-light")
    }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletDark() {
        tablet(state().copy(error = "This board has no label \"Nope\"."), Appearance.Dark)
        compose.captureScreen("quickadd/quickadd-tablet-dark")
    }

    @Config(qualifiers = app.taskeni.android.feature.board.FOLDABLE_WINDOW)
    @Test fun foldableLight() {
        tablet(state(), Appearance.Light)
        compose.captureScreen("quickadd/quickadd-foldable-light")
    }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopDark() {
        tablet(state(), Appearance.Dark)
        compose.captureScreen("quickadd/quickadd-desktop-dark")
    }

    @Test fun largeFont() {
        compose.setContent {
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(androidx.compose.ui.platform.LocalDensity.current.density, 2f),
            ) {
                TaskeniTheme(Appearance.Light) {
                    Surface(Modifier.fillMaxSize(), color = TaskeniTheme.colors.surface) {
                        QuickAddContent(state(), QuickAddActions.Preview, onClose = {}, autoFocus = false)
                    }
                }
            }
        }
        compose.captureScreen("quickadd/quickadd-phone-font200")
    }

    @Test fun chipsKeyboardAndToggle() {
        val r = Recorder()
        phone(state(), Appearance.Light, r)
        compose.onNodeWithText("Tomorrow").performClick()
        compose.onNodeWithText("Add another after this one").performClick()
        compose.onNodeWithContentDescription("New task").performClick()
        compose.onNodeWithContentDescription("New task").performKeyInput { withKeyDown(Key.CtrlLeft) { pressKey(Key.Enter) } }
        compose.onNodeWithContentDescription("Create task").performClick()
        compose.runOnIdle { assertEquals(listOf("due:Tomorrow", "keep:true", "create", "create"), r.calls) }
    }
}
