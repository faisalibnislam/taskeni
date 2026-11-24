package app.taskeni.android.feature.boards

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.feature.board.BoardFixtures
import app.taskeni.android.feature.board.FOLDABLE_WINDOW
import app.taskeni.android.feature.board.TestHost
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private class RecordingBoardsActions : BoardsActions {
    val calls = mutableListOf<String>()
    override fun open(board: BoardItem) { calls += "open:${board.id}" }
    override fun setStarred(board: BoardItem, starred: Boolean) { calls += "star:${board.id}:$starred" }
    override fun refresh() { calls += "refresh" }
    override fun setQuery(query: String) { calls += "query:$query" }
}

private fun sampleState(query: String = ""): BoardsUiState {
    val items = BoardsDirectory.items(BoardFixtures.home(), BoardFixtures.boards())
    return BoardsUiState(loaded = true, sections = BoardsDirectory.sections(items, query), count = items.size, query = query)
}

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class BoardsContentTest {
    @get:Rule val compose = createComposeRule()
    private val actions = RecordingBoardsActions()

    @Test fun showsSectionsAndActs() {
        compose.setContent { TestHost { BoardsContent(sampleState(), actions) } }
        compose.onNodeWithText("Starred").assertIsDisplayed()
        compose.onNodeWithText("Website").performClick()
        assertEquals("open:b_website", actions.calls.last())
        compose.onNodeWithContentDescription("Unstar Marketing").performClick()
        assertEquals("star:b_marketing:false", actions.calls.last())
        compose.onNodeWithText("Search boards").performTextInput("ops")
        assertEquals("query:ops", actions.calls.last())
    }

    @Test fun emptyAndNoMatches() {
        compose.setContent { TestHost { BoardsContent(BoardsUiState(loaded = true), actions) } }
        compose.onNodeWithText("No boards yet").assertIsDisplayed()
    }

    @Test fun noSearchResults() {
        compose.setContent { TestHost { BoardsContent(sampleState("zzz"), actions) } }
        compose.onNodeWithText("No results for “zzz”").assertIsDisplayed()
    }

    private fun shot(name: String, appearance: Appearance) {
        compose.setContent { TestHost(appearance) { BoardsContent(sampleState(), NoBoardsActions) } }
        compose.waitForIdle()
        compose.captureScreen("boards/$name-${appearance.wire}")
    }

    @Test fun phoneLight() = shot("boards-phone", Appearance.Light)
    @Test fun phoneDark() = shot("boards-phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun tabletLight() = shot("boards-tablet", Appearance.Light)
    @Config(qualifiers = Windows.TABLET) @Test fun tabletDark() = shot("boards-tablet", Appearance.Dark)
    @Config(qualifiers = Windows.PHONE, fontScale = 2.0f) @Test fun phoneLargeText() = shot("boards-phone-200pct", Appearance.Light)
    @Config(qualifiers = FOLDABLE_WINDOW) @Test fun foldableLight() = shot("boards-foldable", Appearance.Light)
    @Config(qualifiers = Windows.DESKTOP) @Test fun desktopLight() = shot("boards-desktop", Appearance.Light)
    @Config(qualifiers = Windows.DESKTOP) @Test fun desktopDark() = shot("boards-desktop", Appearance.Dark)

    @Test fun listAndGridShareTheirItemOrder() {
        val sections = sampleState().sections
        val list = boardsKeys(sections, grid = false)
        val grid = boardsKeys(sections, grid = true)
        // Every board is in both, in the same order, so a resize can find the first one on screen.
        assertEquals(list.filter { !it.startsWith("h-") }, grid.filter { !it.startsWith("h-") })
        assertEquals("search", list.first())
    }
}
