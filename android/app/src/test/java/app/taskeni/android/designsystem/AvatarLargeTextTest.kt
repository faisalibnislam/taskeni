package app.taskeni.android.designsystem

import androidx.compose.foundation.layout.Row
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.model.Person
import app.taskeni.android.testing.captureScreen
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Initials stay inside the circle at the largest font scale. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w411dp-h891dp-xxhdpi", fontScale = 2.0f)
class AvatarLargeTextTest {
    @get:Rule val compose = createComposeRule()

    @Test
    fun initialsShowAt200Percent() {
        compose.setContent {
            TaskeniTheme(Appearance.Light) {
                Row {
                    Avatar(Person("u1", "Priya Shah", "teal"), size = 22.dp)
                    Avatar(Person("u2", "Marco Ruiz", "blue"), size = 30.dp)
                    AvatarStack(listOf(Person("u3", "Jun Wei", "amber"), Person("u4", "Amara Cole", "lavender")), size = 22.dp)
                }
            }
        }
        compose.onNodeWithText("PS").assertIsDisplayed()
        compose.onNodeWithText("MR").assertIsDisplayed()
        compose.captureScreen("designsystem/avatars-font200")
    }
}
