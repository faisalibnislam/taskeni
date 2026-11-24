package app.taskeni.android.feature.home

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureModal
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.util.Locale

/** Home's task-set sheet and the Priority dialog (also used by My Tasks), over Home. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class HomeModalsScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private val data = DemoFixtures.load()
    private val loaded = HomeBuilder.build(data.home, data.mine, data.inbox, data.people, localDay = "2026-11-23", hour = 9, locale = Locale.US)
    private val tasks = loaded.yourTasks.values.flatten().distinctBy { it.id }
    private val set = TaskSetUi(TaskSetSource.Soon, TaskSetSource.Soon.title, TaskSets.summary(tasks, loaded.today), tasks, tasks.map { it.boardId }.distinct().size)

    private fun show(appearance: Appearance, modal: @Composable () -> Unit) {
        compose.setContent {
            CompositionLocalProvider(LocalNavigator provides FakeNavigator()) {
                TaskeniTheme(appearance) {
                    Surface(Modifier.fillMaxSize(), color = TaskeniTheme.colors.page) { HomeContent(loaded, HomeActions()) }
                    modal()
                }
            }
        }
    }

    private fun taskSet(name: String, appearance: Appearance = Appearance.Light) {
        show(appearance) { HomeTaskSetSheet(set, loaded.today, TaskCommands(), onAskPriority = {}, onDismiss = {}) }
        compose.captureModal("home/task-set-$name-${appearance.wire}")
    }

    private fun priority(name: String, appearance: Appearance = Appearance.Light) {
        show(appearance) { PriorityDialog(tasks.first(), onPick = {}, onDismiss = {}) }
        compose.captureModal("home/priority-$name-${appearance.wire}")
    }

    @Test fun taskSetPhone() = taskSet("phone")
    @Test fun taskSetPhoneDark() = taskSet("phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun taskSetTablet() = taskSet("tablet")
    @Config(qualifiers = Windows.TABLET) @Test fun taskSetTabletDark() = taskSet("tablet", Appearance.Dark)
    @Test fun priorityPhone() = priority("phone")
    @Test fun priorityPhoneDark() = priority("phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun priorityTablet() = priority("tablet")
}
