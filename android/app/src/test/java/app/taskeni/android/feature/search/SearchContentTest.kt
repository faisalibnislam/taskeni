package app.taskeni.android.feature.search

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isPopup
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.withKeyDown
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.feature.home.FormFactors
import app.taskeni.android.feature.home.pressBack
import app.taskeni.android.feature.home.useKeyboard
import app.taskeni.android.feature.inbox.TestNavigator
import app.taskeni.android.model.BoardsEntry
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

class RecordingSearchActions : SearchActions {
    val calls = mutableListOf<String>()
    override fun setQuery(query: String) { calls += "query $query" }
    override fun retry() { calls += "retry" }
    override fun rememberQuery() { calls += "remember" }
    override fun forget(query: String) { calls += "forget $query" }
    override fun clearRecent() { calls += "clearRecent" }
    override fun setDone(result: SearchResult, done: Boolean) { calls += "done ${result.id} $done" }
    override suspend fun submit(): SearchTarget? = null
}

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class SearchContentTest {
    @get:Rule val compose = createComposeRule()

    private val actions = RecordingSearchActions()
    private val nav = TestNavigator()
    private val opened = mutableListOf<SearchTarget>()
    private var submits = 0
    private val today = "2026-11-23"

    private val boards = listOf(
        BoardsEntry("b_marketing", "Marketing", "megaphone", colorHex = "#FFD6A5", starred = true),
        BoardsEntry("b_website", "Website", "globe", colorHex = "#BDE0FE"),
        BoardsEntry("b_operations", "Operations", "briefcase", colorHex = "#A8EABD", private = true),
    )

    private val start = SearchUiState(recent = listOf("launch brief", "TSK-20", "pricing"), boards = boards.map(SearchModel::board))

    private fun results(q: String = "launch"): SearchUiState {
        val words = SearchModel.words(q)
        val tasks = listOf(
            TaskSummary("t3", "TSK-12", "Write the launch brief", "Marketing", "b_marketing", "Doing", priority = "urgent", dueDate = today, dueTime = "15:00", match = "title"),
            TaskSummary("t13", "TSK-34", "Social posts for launch week", "Marketing", "b_marketing", "Review", dueDate = "2026-11-25", match = "title"),
            TaskSummary("t6", "TSK-20", "Record the product tour", "Marketing", "b_marketing", "Doing", priority = "high", dueDate = "2026-11-24",
                match = "comment", snippet = "Let's keep it under two minutes for the launch page."),
            TaskSummary("t15", "TSK-6", "Pick the launch date", "Marketing", "b_marketing", "Done", done = true, match = "title"),
        )
        return SearchUiState(
            query = q, phase = SearchPhase.Done(q),
            results = tasks.map { SearchModel.result(it, words, today) },
            places = SearchModel.places(q, boards + BoardsEntry("b_launch", "Launch plan", "rocket", colorHex = "#FFC8DD")),
            boards = boards.map(SearchModel::board),
        )
    }

    private fun show(state: SearchUiState, appearance: Appearance = Appearance.Light, autoFocus: Boolean = false) {
        compose.setContent {
            CompositionLocalProvider(LocalNavigator provides nav) {
                TaskeniTheme(appearance) {
                    SearchContent(state, actions, onOpen = { opened += it }, onSubmit = { submits++ }, autoFocus = autoFocus)
                }
            }
        }
    }

    // ---- Screenshots ----

    @Test fun startPhoneLight() { show(start); compose.onNodeWithText("Recent searches").assertIsDisplayed(); compose.captureScreen("search/search-start-phone-light") }

    @Test fun startPhoneDark() { show(start, Appearance.Dark); compose.captureScreen("search/search-start-phone-dark") }

    @Test fun resultsPhoneLight() { show(results()); compose.onNodeWithText("4 tasks").assertIsDisplayed(); compose.captureScreen("search/search-results-phone-light") }

    @Test fun resultsPhoneDark() { show(results(), Appearance.Dark); compose.captureScreen("search/search-results-phone-dark") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun resultsTabletLight() { show(results()); compose.captureScreen("search/search-results-tablet-light") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun startTabletDark() { show(start, Appearance.Dark, autoFocus = true); compose.captureScreen("search/search-start-tablet-dark") }

    @Test fun noResults() {
        show(SearchUiState(query = "zzzz", phase = SearchPhase.Done("zzzz")))
        compose.onNodeWithText("No results for “zzzz”").assertIsDisplayed()
        compose.onNodeWithText("Check the spelling, or try a task key such as TSK-12.").assertIsDisplayed()
        compose.captureScreen("search/search-none-phone-light")
    }

    @Test fun welcomeWhenNothingYet() {
        show(SearchUiState())
        compose.onNodeWithText("Search your work").assertIsDisplayed()
    }

    @Test fun failedRetries() {
        show(SearchUiState(query = "brief", phase = SearchPhase.Failed("brief", "You're offline.")))
        compose.onNodeWithText("Search didn't work").assertIsDisplayed()
        compose.onNodeWithText("Try again").performClick()
        assertEquals("retry", actions.calls.last())
    }

    // ---- Behaviour ----

    @Test fun recentAndBoardsAct() {
        show(start)
        compose.onNodeWithText("TSK-20").performClick()
        assertEquals("query TSK-20", actions.calls.last())
        compose.onNodeWithContentDescription("Remove pricing").performClick()
        assertEquals("forget pricing", actions.calls.last())
        compose.onNodeWithContentDescription("Clear recent searches").performClick()
        assertEquals("clearRecent", actions.calls.last())
        compose.onNodeWithText("Website").performClick()
        assertEquals(PlaceKind.Board, (opened.last() as SearchTarget.Place).place.kind)
    }

    @Test fun resultsOpenAndComplete() {
        show(results())
        compose.onNodeWithText("Write the launch brief").performClick()
        assertEquals(SearchTarget.Task("t3"), opened.last())
        compose.onNodeWithContentDescription("Done: Write the launch brief").performClick()
        assertEquals("done t3 true", actions.calls.last())
        compose.onNodeWithText("Launch plan").performClick()
        assertEquals("Launch plan", (opened.last() as SearchTarget.Place).place.title)
    }

    @OptIn(ExperimentalTestApi::class)
    @Test fun keyboardEnterSubmitsEscapeClears() {
        show(results(), autoFocus = true)
        val field = compose.onNode(hasSetTextAction())
        field.assertIsFocused()
        field.performKeyInput { pressKey(Key.Enter) }
        assertEquals(1, submits)
        field.performKeyInput { pressKey(Key.Escape) }
        assertEquals("query ", actions.calls.last())
        field.performTextInput("x")
        assertEquals("query xlaunch", actions.calls.last()) // typed at the cursor
    }

    // ---- Adaptive behaviour ----

    @Config(qualifiers = FormFactors.FOLDABLE)
    @Test fun foldableResults() { show(results()); compose.captureScreen("search/search-results-foldable-light") }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopResultsLight() { show(results()); compose.captureScreen("search/search-results-desktop-light") }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopStartDark() { show(start, Appearance.Dark); compose.captureScreen("search/search-start-desktop-dark") }

    @Test fun backClearsTheSearchOnPhones() {
        show(results())
        compose.pressBack()
        assertEquals("query ", actions.calls.last())
    }

    @Config(qualifiers = Windows.TABLET)
    @Test fun backBelongsToTheTaskPaneOnWideWindows() {
        show(results())
        compose.pressBack()
        assertTrue(actions.calls.none { it.startsWith("query") })
    }

    @OptIn(ExperimentalTestApi::class)
    @Test fun ctrlFReturnsToTheField() {
        show(results())
        val row = compose.onNodeWithText("Write the launch brief")
        compose.useKeyboard()
        row.performSemanticsAction(SemanticsActions.RequestFocus)
        row.performKeyInput { withKeyDown(Key.CtrlLeft) { pressKey(Key.F) } }
        compose.onNode(hasSetTextAction()).assertIsFocused()
    }

    @Test fun longPressOrRightClickOffersActions() {
        show(results())
        compose.onNodeWithText("Write the launch brief").performTouchInput { longClick() }
        compose.onNode(hasText("Mark done") and hasAnyAncestor(isPopup())).performClick()
        assertEquals("done t3 true", actions.calls.last())
    }

    @Test fun clearButtonHasATooltip() {
        show(results())
        compose.onNodeWithContentDescription("Clear search").performTouchInput { longClick() }
        compose.onNode(hasText("Clear search (Esc)") and hasAnyAncestor(isPopup())).assertIsDisplayed()
    }
}
