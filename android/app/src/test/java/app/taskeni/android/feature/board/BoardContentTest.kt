package app.taskeni.android.feature.board

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.testing.Windows
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@RunWith(AndroidJUnit4::class)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class BoardContentTest {
    @get:Rule val compose = createComposeRule()
    private val actions = RecordingBoardActions()

    @Test fun boardViewShowsColumnsCardsAndComposer() {
        compose.setContent { TestHost { BoardContent(BoardFixtures.state(BoardView.Board), actions) } }
        compose.onNodeWithText("Marketing").assertIsDisplayed()
        compose.onNodeWithText("To do").assertIsDisplayed()
        val card = compose.onNode(hasContentDescription("Draft September product notes", substring = true).and(SemanticsMatcher.keyIsDefined(SemanticsActions.OnClick)))
        card.assertIsDisplayed()
        card.performClick()
        assertEquals("open:t7", actions.calls.last())

        compose.onAllNodesWithText("Add a card")[0].performClick()
        compose.onNodeWithText("Task name").performTextInput("Plan the webinar")
        compose.onNodeWithText("Add task").performClick()
        assertEquals("add:l_m1:Plan the webinar:null", actions.calls.last())
    }

    @Test fun cardsOfferMovesToTalkBack() {
        compose.setContent { TestHost { BoardContent(BoardFixtures.state(BoardView.Board), actions) } }
        val card = compose.onNode(hasContentDescription("Draft September product notes", substring = true).and(SemanticsMatcher.keyIsDefined(SemanticsActions.CustomActions)))
        val labels = card.fetchSemanticsNode().config[SemanticsActions.CustomActions].map { it.label }
        assertEquals(listOf("Mark as done", "Move to In progress", "Move to Review", "Move to Done", "Move to bottom"), labels)
        card.fetchSemanticsNode().config[SemanticsActions.CustomActions].first { it.label == "Move to Review" }.action()
        assertEquals("move:t7:l_m3:null", actions.calls.last())
    }

    @Test fun switcherSelectsAView() {
        compose.setContent { TestHost { BoardContent(BoardFixtures.state(BoardView.Board), actions) } }
        compose.onNodeWithText("Calendar").performClick()
        assertEquals("view:calendar", actions.calls.last())
        compose.onNodeWithContentDescription("New task").performClick()
        assertEquals("new", actions.calls.last())
    }

    @Test fun listViewShowsSectionsWithDoneCollapsed() {
        compose.setContent { TestHost { BoardContent(BoardFixtures.state(BoardView.List), actions) } }
        compose.onNodeWithText("Write the launch brief").assertIsDisplayed()
        assertTrue(compose.onAllNodesWithText("Final pricing decision").fetchSemanticsNodes().isEmpty())
        val done = hasText("Done").and(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Collapsed"))
        compose.onNode(hasScrollToNodeAction()).performScrollToNode(done)
        compose.onNode(done).performClick()
        assertEquals("fold:done", actions.calls.last())
    }

    @Test fun calendarShowsTheMonthAndPages() {
        compose.setContent { TestHost { BoardContent(BoardFixtures.state(BoardView.Calendar), actions) } }
        compose.onNodeWithText("November 2026").assertIsDisplayed()
        compose.onNodeWithText("Monday, November 23").assertIsDisplayed()
        compose.onNodeWithText("Write the launch brief").assertIsDisplayed()
        compose.onNodeWithContentDescription("Next month").performClick()
        assertEquals("month:1", actions.calls.last())
        compose.onNodeWithContentDescription("Wednesday, November 25, 1 task").performClick()
        assertEquals("day:2026-11-25", actions.calls.last())
    }

    /** The dialog itself isn't opened: under Robolectric any text field inside an AlertDialog never idles. */
    @Test fun calendarOffersAddOnTheSelectedDay() {
        compose.setContent { TestHost { BoardContent(BoardFixtures.state(BoardView.Calendar, selected = "2026-11-25"), actions) } }
        compose.onNodeWithContentDescription("Add a task due Wednesday, November 25").assertIsDisplayed()
        compose.onNodeWithText("Social posts for launch week").assertIsDisplayed()
        compose.onNodeWithText("No due date").assertExists()
    }

    @Test fun errorWithoutABoardOffersTryAgain() {
        val state = BoardUiState("b_x", "Roadmap", viewResolved = true, error = "You're offline.")
        compose.setContent { TestHost { BoardContent(state, actions) } }
        compose.onNodeWithText("Couldn't open Roadmap").assertIsDisplayed()
        compose.onNodeWithText("Try again").performClick()
        assertEquals("refresh", actions.calls.last())
    }
}
