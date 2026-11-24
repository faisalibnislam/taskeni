package app.taskeni.android.feature.task

import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.testing.Windows
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** The task page keeps drafts and open dialogs when the activity is recreated (rotation, folding, resizing). */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class TaskRestoreTest {
    @get:Rule val compose = createComposeRule()

    @Test fun commentDraftSurvivesRecreation() {
        val restore = StateRestorationTester(compose)
        restore.setContent { Frame(Appearance.Light) { CommentComposer(TaskFixtures.state(), TaskActions.Preview) } }
        compose.onNodeWithContentDescription("Comment").performTextInput("Looks good, ship it")
        restore.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("Looks good, ship it").assertExists()
    }

    @Test fun moreMenuStaysOpenAcrossRecreation() {
        val restore = StateRestorationTester(compose)
        restore.setContent {
            Frame(Appearance.Light) { TaskContent(TaskFixtures.state(), TaskActions.Preview, onBack = {}, onOpenTask = {}, onOpenBoard = { _, _ -> }) }
        }
        compose.onNodeWithContentDescription("More").performClick()
        restore.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("Open Marketing").assertExists()
    }

    @Config(qualifiers = Windows.PHONE)
    @Test fun phoneTaskKeepsItsBackButton() {
        compose.setContent {
            Frame(Appearance.Light) { TaskContent(TaskFixtures.state(), TaskActions.Preview, onBack = {}, onOpenTask = {}, onOpenBoard = { _, _ -> }) }
        }
        compose.onNodeWithContentDescription("Back").assertExists()
    }
}
