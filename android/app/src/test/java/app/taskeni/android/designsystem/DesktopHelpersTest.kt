package app.taskeni.android.designsystem

import androidx.compose.foundation.layout.Row
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.testing.captureScreen
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w411dp-h200dp-xxhdpi")
class DesktopHelpersTest {
    @get:Rule val compose = createComposeRule()

    @Test fun tooltipIconButtonKeepsItsLabelAndClick() {
        var clicks by mutableIntStateOf(0)
        compose.setContent {
            TaskeniTheme(Appearance.Light) {
                Row {
                    TooltipIconButton("plus", "New task", onClick = { clicks++ }, shortcut = "Ctrl+N")
                    BackIconButton(onClick = {})
                    TooltipIconButton("trash", "Delete", onClick = {}, enabled = false)
                }
            }
        }
        // The tooltip adds the shortcut; TalkBack keeps the plain label.
        compose.onNodeWithContentDescription("New task").assertHasClickAction().performClick()
        compose.onNodeWithContentDescription("Back").assertHasClickAction()
        assertEquals(1, clicks)
        compose.captureScreen("designsystem/tooltip-icon-buttons")
    }
}
