package app.taskeni.android.shell

import android.view.KeyEvent
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteType
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.window.core.layout.WindowSizeClass
import app.taskeni.android.designsystem.Metrics
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** Keyboard shortcuts and window-size decisions of the shell. */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36])
class ShellInputTest {
    private val ctrl = KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON

    @Test fun ctrlShortcuts() {
        assertEquals(ShellCommand.NewTask, Shortcuts.match(KeyEvent.KEYCODE_N, ctrl))
        assertEquals(ShellCommand.Search, Shortcuts.match(KeyEvent.KEYCODE_K, ctrl))
        assertEquals(ShellCommand.Search, Shortcuts.match(KeyEvent.KEYCODE_F, ctrl))
        assertEquals(ShellCommand.SelectTab(Tab.Home), Shortcuts.match(KeyEvent.KEYCODE_1, ctrl))
        assertEquals(ShellCommand.SelectTab(Tab.Boards), Shortcuts.match(KeyEvent.KEYCODE_4, ctrl))
        assertEquals(ShellCommand.SelectTab(Tab.Search), Shortcuts.match(KeyEvent.KEYCODE_5, ctrl))
        assertEquals(ShellCommand.Settings, Shortcuts.match(KeyEvent.KEYCODE_COMMA, ctrl))
        assertEquals(ShellCommand.Refresh, Shortcuts.match(KeyEvent.KEYCODE_R, ctrl))
        assertEquals(ShellCommand.Refresh, Shortcuts.match(KeyEvent.KEYCODE_F5, 0))
        assertEquals(ShellCommand.CloseDetail, Shortcuts.match(KeyEvent.KEYCODE_ESCAPE, 0))
    }

    @Test fun plainTypingAndOtherModifiersAreLeftAlone() {
        assertNull(Shortcuts.match(KeyEvent.KEYCODE_N, 0))
        assertNull(Shortcuts.match(KeyEvent.KEYCODE_1, 0))
        assertNull(Shortcuts.match(KeyEvent.KEYCODE_N, ctrl or KeyEvent.META_SHIFT_ON))
        assertNull(Shortcuts.match(KeyEvent.KEYCODE_A, ctrl)) // select all stays the text field's
        assertNull(Shortcuts.match(KeyEvent.KEYCODE_N, ctrl, repeatCount = 1)) // held key
        assertNull(Shortcuts.match(KeyEvent.KEYCODE_6, ctrl))
    }

    @Test fun helperListsExactlyWhatIsHandled() {
        val group = Shortcuts.helperGroup()
        assertEquals(Shortcuts.all.size, group.items.size)
        group.items.forEach { info -> assertEquals(info.label.toString(), Shortcuts.all.first { it.keyCode == info.keycode && it.modifiers == info.modifiers }.label) }
    }

    @Test fun navigationByWindowWidth() {
        // Window size classes as the breakpoints bucket them (phone, foldable, tablet, desktop).
        fun type(minWidth: Int) = navigationTypeFor(WindowSizeClass(minWidth, 480))
        assertEquals(NavigationSuiteType.ShortNavigationBarCompact, type(0))
        assertEquals(NavigationSuiteType.WideNavigationRailCollapsed, type(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND))
        assertEquals(NavigationSuiteType.WideNavigationRailExpanded, type(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND))
        assertEquals(NavigationSuiteType.WideNavigationRailExpanded, type(WindowSizeClass.WIDTH_DP_EXTRA_LARGE_LOWER_BOUND))
        // A phone in landscape: wide but short, so the compact rail.
        assertEquals(NavigationSuiteType.WideNavigationRailCollapsed, navigationTypeFor(WindowSizeClass(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND, 0)))
    }

    @Test fun listPaneWidthGrowsWithTheWindowWithinBounds() {
        assertEquals(Metrics.listPaneMinWidth, listPaneWidth(700.dp))
        assertEquals(1060.dp * 0.38f, listPaneWidth(1060.dp))
        assertEquals(Metrics.listPaneMaxWidth, listPaneWidth(1380.dp))
    }
}
