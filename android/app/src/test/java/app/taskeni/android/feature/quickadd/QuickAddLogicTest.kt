package app.taskeni.android.feature.quickadd

import androidx.compose.ui.text.input.TextFieldValue
import androidx.lifecycle.SavedStateHandle
import app.taskeni.android.data.NewTask
import app.taskeni.android.data.UserMessage
import app.taskeni.android.data.UserMessages
import app.taskeni.android.domain.QuickAddPriority
import app.taskeni.android.domain.QuickAddToken
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardListRef
import app.taskeni.android.model.BoardsEntry
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.Person
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.network.ApiException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class QuickAddLogicTest {
    private class FakeSource : QuickAddSource {
        val boardsFlow = MutableStateFlow<List<BoardsEntry>?>(listOf(
            BoardsEntry("b_web", "Website", lists = listOf(BoardListRef("l_w1", "Backlog"), BoardListRef("l_w2", "This week"))),
            BoardsEntry("b_mkt", "Marketing", starred = true, lists = listOf(BoardListRef("l_m1", "To do"))),
        ))
        override val boards: Flow<List<BoardsEntry>?> = boardsFlow
        override val people = MutableStateFlow<List<Person>?>(listOf(Person("u_marco", "Marco Ruiz"), Person("u_dana", "Dana Fisk")))
        val onlineFlow = MutableStateFlow(true)
        override val online: Flow<Boolean> = onlineFlow
        val details = MutableStateFlow(mapOf("b_mkt" to BoardDetail("b_mkt", labels = listOf(LabelTag("lb1", "Launch")))))
        override fun board(id: String) = details.map { it[id] }
        override suspend fun refreshBoards() = Unit
        override suspend fun refreshPeople() = Unit
        override suspend fun refreshBoard(id: String) = Unit
        var last: String? = null
        override suspend fun lastBoard() = last
        override suspend fun setLastBoard(id: String) { last = id }
        val sent = mutableListOf<Pair<NewTask, String>>()
        var answer: (NewTask) -> TaskSummary? = { TaskSummary("t_new", "TSK-41", it.title, boardId = it.board) }
        override suspend fun create(task: NewTask, clientKey: String): TaskSummary? { sent += task to clientKey; return answer(task) }
    }

    private fun setup(block: suspend kotlinx.coroutines.test.TestScope.(FakeSource, QuickAddLogic, MutableList<UserMessage>, MutableList<QuickAddEvent>) -> Unit) =
        runTest(UnconfinedTestDispatcher()) {
            val source = FakeSource()
            val messages = UserMessages()
            val shown = mutableListOf<UserMessage>()
            backgroundScope.launch { messages.messages.collect { shown += it } }
            var n = 0
            val logic = QuickAddLogic(source, messages, backgroundScope) { "ck_${++n}" }
            val events = mutableListOf<QuickAddEvent>()
            backgroundScope.launch { logic.events.collect { events += it } }
            block(source, logic, shown, events)
        }

    @Test fun defaultsToTheStarredBoardThenTheLastUsed() = setup { source, logic, _, _ ->
        logic.open(null, null, null)
        assertEquals("b_mkt", logic.state.value.boardId)
        assertEquals(listOf("b_mkt", "b_web"), logic.state.value.boards.map { it.id })
        logic.open("b_web", "l_w2", "Fix footer")
        assertEquals("b_web", logic.state.value.boardId)
        assertEquals("l_w2", logic.state.value.listId)
        assertEquals("Fix footer", logic.state.value.line.text)
        logic.open(null, null, null)
        assertEquals("b_web", logic.state.value.boardId)
    }

    @Test fun parsesAsYouTypeWithTheBoardsLabels() = setup { _, logic, _, _ ->
        logic.open("b_mkt", null, null)
        logic.onText(TextFieldValue("Write brief tomorrow 3pm !high #Launch @Marco"))
        val kinds = logic.state.value.parsed!!.tokens.map { it.kind }.toSet()
        assertEquals(setOf(QuickAddToken.Kind.DATE, QuickAddToken.Kind.TIME, QuickAddToken.Kind.PRIORITY, QuickAddToken.Kind.LABEL, QuickAddToken.Kind.ASSIGNEE), kinds)
        assertEquals("Write brief", logic.state.value.parsed!!.title)
    }

    @Test fun createsSendsNamesAndCloses() = setup { source, logic, shown, events ->
        logic.open("b_mkt", null, "Write brief !high #Launch @Marco")
        logic.pickDue(QuickDue.Tomorrow)
        logic.onDescription("One page")
        var opened: String? = null
        logic.create { opened = it }
        val (body, key) = source.sent.single()
        assertEquals("b_mkt", body.board)
        assertEquals("Write brief", body.title)
        assertEquals("high", body.priority)
        assertEquals(listOf("Launch"), body.labels)
        assertEquals(listOf("marco"), body.assignees)
        assertEquals("One page", body.description)
        assertEquals(app.taskeni.android.domain.DueText.add(1, logic.state.value.today), body.dueDate)
        assertEquals("ck_1", key)
        assertEquals("Added TSK-41", shown.single().text)
        shown.single().action!!.invoke()
        assertEquals("t_new", opened)
        assertEquals(listOf(QuickAddEvent.Success, QuickAddEvent.Close), events)
        assertEquals("", logic.state.value.line.text)
        assertNull(logic.state.value.due)
        assertEquals("b_mkt", source.last)
    }

    @Test fun keepAddingStaysOpen() = setup { source, logic, _, events ->
        logic.open("b_web", "l_w2", null)
        logic.setKeepAdding(true)
        logic.onText(TextFieldValue("First"))
        logic.create()
        logic.onText(TextFieldValue("Second"))
        logic.pickPriority(QuickAddPriority.URGENT)
        logic.create()
        assertEquals(listOf("First", "Second"), source.sent.map { it.first.title })
        assertEquals(listOf("l_w2", "l_w2"), source.sent.map { it.first.list })
        assertEquals("urgent", source.sent[1].first.priority)
        assertEquals(listOf(QuickAddEvent.Success, QuickAddEvent.Success), events)
        assertEquals("Added TSK-41", logic.state.value.added)
    }

    @Test fun offlineIsQueued() = setup { source, logic, shown, events ->
        source.answer = { null }
        logic.open("b_web", null, "Call the printer")
        logic.create()
        assertEquals("Saved. It will be added when you're back online.", shown.single().text)
        assertTrue(QuickAddEvent.Close in events)
    }

    @Test fun unknownLabelRetriesStrictWithTheSameKey() = setup { source, logic, shown, _ ->
        var calls = 0
        source.answer = { t ->
            if (calls++ == 0) throw ApiException.Rejected("This board has no label \"Nope\".")
            TaskSummary("t9", "TSK-9", t.title)
        }
        logic.open("b_web", null, "Ship it #Nope")
        logic.create()
        assertEquals(2, source.sent.size)
        assertEquals(listOf("Nope"), source.sent[0].first.labels)
        assertEquals("Ship it #Nope", source.sent[1].first.title)
        assertNull(source.sent[1].first.labels)
        assertEquals(source.sent[0].second, source.sent[1].second)
        assertTrue(shown.single().text.startsWith("Added TSK-9. This board has no label"))
        assertTrue(shown.single().text.endsWith("Left it in the title."))
    }

    @Test fun refusalShowsTheErrorAndKeepsTheLine() = setup { source, logic, _, events ->
        source.answer = { throw ApiException.Forbidden("You can't add tasks to this board.") }
        logic.open("b_web", null, "Something")
        logic.create()
        assertEquals("You can't add tasks to this board.", logic.state.value.error)
        assertEquals("Something", logic.state.value.line.text)
        assertEquals(listOf(QuickAddEvent.Failure), events)
        // The same line to the same board reuses the key, so a retry can't make two tasks.
        source.answer = { TaskSummary("t1", "TSK-1", it.title) }
        logic.create()
        assertEquals(source.sent[0].second, source.sent[1].second)
    }

    @Test fun blankLineIsNotSent() = setup { source, logic, _, events ->
        logic.open("b_web", null, "   ")
        assertEquals(false, logic.state.value.canCreate)
        logic.create()
        assertTrue(source.sent.isEmpty())
        assertTrue(events.isEmpty())
    }

    /** The draft is written to saved state as it's typed and comes back in a new view model (process death). */
    @Test fun draftSurvivesTheProcessBeingEnded() = runTest(UnconfinedTestDispatcher()) {
        val handle = SavedStateHandle()
        val first = QuickAddLogic(FakeSource(), UserMessages(), backgroundScope, handle)
        first.onText(TextFieldValue("Write brief fri 3pm"))
        first.onDescription("One page")
        assertEquals("Write brief fri 3pm", handle.get<String>(QuickAddLogic.SAVED_LINE))
        val restored = SavedStateHandle(
            mapOf(
                QuickAddLogic.SAVED_LINE to handle.get<String>(QuickAddLogic.SAVED_LINE),
                QuickAddLogic.SAVED_DESCRIPTION to handle.get<String>(QuickAddLogic.SAVED_DESCRIPTION),
            ),
        )
        val second = QuickAddLogic(FakeSource(), UserMessages(), backgroundScope, restored)
        assertEquals("Write brief fri 3pm", second.state.value.line.text)
        assertEquals("One page", second.state.value.description)
        assertTrue(second.state.value.showDescription)
    }
}
