package app.taskeni.android.feature.board

import android.view.KeyEvent as NativeKeyEvent
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.testing.Windows
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** A foldable's inner screen, unfolded (between the phone and tablet sizes in [Windows]). */
internal const val FOLDABLE_WINDOW = "w673dp-h841dp-xxhdpi"

/** Board behaviour for big screens, keyboards and configuration changes. */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class BoardAdaptiveTest {
    @get:Rule val compose = createComposeRule()

    private class Recorder : BoardActions {
        val calls = mutableListOf<String>()
        override fun refresh() { calls += "refresh" }
        override fun newTask() { calls += "new" }
        override fun selectView(view: BoardView) { calls += "view:${view.name}" }
        override fun shiftMonth(by: Int) { calls += "month:$by" }
    }

    private fun key(code: Int, meta: Int = 0, repeat: Int = 0) =
        KeyEvent(NativeKeyEvent(0L, 0L, NativeKeyEvent.ACTION_DOWN, code, repeat, meta))

    @Test fun droppedTextBecomesOneCardPerLine() {
        assertEquals(listOf("Call the printer", "Book the venue"), droppedTitles("  Call the printer \n\n Book the venue\n"))
        assertEquals(25, droppedTitles((1..40).joinToString("\n") { "Task $it" }).size)
        assertTrue(droppedTitles(" \n ").isEmpty())
        assertEquals(500, droppedTitles("x".repeat(900)).single().length)
    }

    @Test fun columnsFillWideWindowsAndOneFillsAPhone() {
        // Phone: one column, the next peeking in.
        assertEquals(371.dp, columnWidth(411.dp, 16.dp, 8.dp, wide = false, count = 4))
        // Desktop-sized window: as many 280–360 dp columns as fit.
        val w = columnWidth(1400.dp, 24.dp, 16.dp, wide = true, count = 4)
        assertTrue(w in 280.dp..360.dp)
        // A medium window shows one roomy column (capped at 360 dp).
        assertEquals(360.dp, columnWidth(600.dp, 24.dp, 16.dp, wide = true, count = 6))
        // 200% text: wider columns (448–576 dp).
        assertTrue(columnWidth(1280.dp, 24.dp, 16.dp, wide = true, count = 4, fontScale = 2f) >= 448.dp)
    }

    @Test fun shortcutsRefreshAddAndSwitchViews() {
        val r = Recorder()
        assertTrue(boardKey(key(NativeKeyEvent.KEYCODE_R, NativeKeyEvent.META_CTRL_ON), BoardView.Board, r))
        assertTrue(boardKey(key(NativeKeyEvent.KEYCODE_F5), BoardView.Board, r))
        // Holding Ctrl+R doesn't refresh again and again.
        assertTrue(boardKey(key(NativeKeyEvent.KEYCODE_R, NativeKeyEvent.META_CTRL_ON, repeat = 3), BoardView.Board, r))
        assertTrue(boardKey(key(NativeKeyEvent.KEYCODE_N, NativeKeyEvent.META_CTRL_ON), BoardView.Board, r))
        assertTrue(boardKey(key(NativeKeyEvent.KEYCODE_2, NativeKeyEvent.META_CTRL_ON or NativeKeyEvent.META_SHIFT_ON), BoardView.Board, r))
        // Ctrl+2 alone belongs to the navigation (My tasks), not the board.
        assertFalse(boardKey(key(NativeKeyEvent.KEYCODE_2, NativeKeyEvent.META_CTRL_ON), BoardView.Board, r))
        // Page Up/Down only page months in Calendar.
        assertFalse(boardKey(key(NativeKeyEvent.KEYCODE_PAGE_DOWN), BoardView.Board, r))
        assertTrue(boardKey(key(NativeKeyEvent.KEYCODE_PAGE_DOWN), BoardView.Calendar, r))
        assertEquals(listOf("refresh", "refresh", "new", "view:List", "month:1"), r.calls)
    }

    @Test fun noRefreshButtonOnTheBar() {
        compose.setContent { TestHost { BoardContent(BoardFixtures.state(BoardView.Board), NoBoardActions) } }
        compose.onNodeWithContentDescription("Refresh").assertDoesNotExist()
        compose.onNodeWithContentDescription("New task").assertExists()
    }

    /** The add-card composer and what's typed in it survive the activity being recreated (rotation, fold, resize). */
    @Test fun addCardDraftSurvivesRecreation() {
        val restore = StateRestorationTester(compose)
        restore.setContent { TestHost { BoardContent(BoardFixtures.state(BoardView.Board), NoBoardActions) } }
        compose.onAllNodesWithText("Add a card")[0].performClick()
        compose.onNodeWithText("Task name").performTextInput("Order the banners")
        restore.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("Order the banners").assertExists()
    }

    /** The New list dialog stays open, with its text, across recreation (a desktop window shows the Add list ghost). */
    @Config(qualifiers = Windows.DESKTOP)
    @Test fun newListDialogSurvivesRecreation() {
        val restore = StateRestorationTester(compose)
        restore.setContent { TestHost { BoardColumnsView(BoardFixtures.state(BoardView.Board), NoBoardActions) } }
        compose.onNodeWithText("Add another list").performClick()
        compose.onNodeWithText("List name").performTextInput("Ideas")
        restore.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("New list").assertExists()
        compose.onNodeWithText("Ideas").assertExists()
    }
}
