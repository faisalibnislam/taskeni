package app.taskeni.android.feature.search

import androidx.lifecycle.SavedStateHandle
import app.taskeni.android.data.DemoApi
import app.taskeni.android.data.UserMessage
import app.taskeni.android.data.UserMessages
import app.taskeni.android.model.BoardsEntry
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.network.ApiException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Search over [DemoApi]'s tasks and boards, with recent searches in memory. */
class FakeSearchSource(private val demo: DemoApi = DemoApi()) : SearchSource {
    var failNext: ApiException? = null
    val searches = mutableListOf<String>()
    val done = mutableListOf<String>()
    override val boards = MutableStateFlow<List<BoardsEntry>>(emptyList())
    override val recent = MutableStateFlow<List<String>>(emptyList())

    override suspend fun search(query: String): List<TaskSummary> {
        searches += query
        failNext?.let { failNext = null; throw it }
        return demo.search(query, 40)
    }
    override suspend fun refreshBoards() { boards.value = demo.boards().boards }
    override suspend fun saveRecent(list: List<String>) { recent.value = list }
    override suspend fun setDone(taskId: String, done: Boolean) {
        failNext?.let { failNext = null; throw it }
        this.done += "$taskId $done"
    }
}

class SearchModelTest {
    @Test fun hitsAreMergedAndCaseInsensitive() {
        assertEquals(listOf(0..5, 11..16), SearchModel.hits("Launch the launch", listOf("launch")))
        assertEquals(listOf(6..11, 13..17), SearchModel.hits("Write Launch brief", listOf("launch", "brief")))
        // Overlapping words become one range.
        assertEquals(listOf(0..6), SearchModel.hits("pricing", listOf("pric", "icing")))
        assertEquals(emptyList<IntRange>(), SearchModel.hits("Pricing", emptyList()))
    }

    @Test fun rememberKeepsEightNewestOnce() {
        var r = emptyList<String>()
        for (q in listOf("a", "brief", "launch", "BRIEF")) r = SearchModel.remember(r, q)
        assertEquals(listOf("BRIEF", "launch"), r)
        r = (1..10).fold(emptyList()) { acc, i -> SearchModel.remember(acc, "query $i") }
        assertEquals(8, r.size)
        assertEquals("query 10", r.first())
    }

    @Test fun placesMatchNamesKeywordsAndBoards() {
        val boards = listOf(BoardsEntry("b1", "Marketing"), BoardsEntry("b2", "Website"), BoardsEntry("b3", "Team offsite"))
        assertEquals(listOf("Inbox"), SearchModel.places("inb", boards).map { it.title })
        assertEquals(listOf("Inbox"), SearchModel.places("mentions", boards).map { it.title })
        assertEquals(listOf("Website", "Team offsite"), SearchModel.places("site", boards).map { it.title })
        assertEquals(listOf("Settings"), SearchModel.places("appear", boards).map { it.title })
        assertEquals(emptyList<String>(), SearchModel.places("m", boards).map { it.title })
    }

    @Test fun resultShowsWhereItMatched() {
        val t = TaskSummary("t3", "TSK-12", "Write the launch brief", board = "Marketing", list = "Doing", match = "comment", snippet = "I added the pricing notes")
        val r = SearchModel.result(t, listOf("pricing"), "2026-11-23")
        assertEquals("TSK-12 · Marketing · Doing", r.detail)
        assertEquals("In a comment", r.snippetLabel)
        assertEquals("message-square", r.snippetIcon)
        assertEquals(listOf(12..18), r.snippetHits)
        assertNull(SearchModel.result(t.copy(match = "title"), listOf("launch"), "2026-11-23").snippet)
        assertEquals(listOf(10..15), SearchModel.result(t.copy(match = "title"), listOf("launch"), "2026-11-23").titleHits)
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class SearchViewModelTest {
    private val main = UnconfinedTestDispatcher()
    @Before fun setUp() = Dispatchers.setMain(main)
    @After fun tearDown() = Dispatchers.resetMain()

    private class Env(val source: FakeSearchSource, val vm: SearchViewModel, val shown: List<UserMessage>) {
        val state get() = vm.state.value
    }

    private fun test(saved: SavedStateHandle = SavedStateHandle(), block: suspend TestScope.(Env) -> Unit) = runTest(main) {
        val source = FakeSearchSource()
        val messages = UserMessages()
        val shown = mutableListOf<UserMessage>()
        backgroundScope.launch { messages.messages.collect { shown += it } }
        val vm = SearchViewModel(source, messages, saved)
        backgroundScope.launch { vm.state.collect {} }
        advanceUntilIdle()
        block(Env(source, vm, shown))
    }

    @Test fun startPageShowsBoards() = test { env ->
        assertTrue(env.state.showsStart)
        assertEquals(listOf("Marketing", "Website", "Operations"), env.state.boards.map { it.title })
    }

    @Test fun debouncesAndSearchesFromTwoCharacters() = test { env ->
        env.vm.setQuery("l")
        advanceUntilIdle()
        assertTrue(env.source.searches.isEmpty())

        env.vm.setQuery("la")
        env.vm.setQuery("lau")
        env.vm.setQuery("launch")
        advanceTimeBy(200)
        assertTrue(env.source.searches.isEmpty())
        advanceUntilIdle()
        assertEquals(listOf("launch"), env.source.searches)
        assertEquals(SearchPhase.Done("launch"), env.state.phase)
        assertTrue(env.state.results.any { it.title == "Write the launch brief" })
        assertTrue(env.state.results.first().titleHits.isNotEmpty())

        // The same query again doesn't search twice.
        env.vm.setQuery("launch ")
        advanceUntilIdle()
        assertEquals(1, env.source.searches.size)
    }

    @Test fun placesAppearAtOnce() = test { env ->
        env.vm.setQuery("market")
        assertEquals(listOf("Marketing"), env.state.places.map { it.title })
    }

    @Test fun noResultsAndFailure() = test { env ->
        env.vm.setQuery("zzzz")
        advanceUntilIdle()
        assertEquals(SearchPhase.Done("zzzz"), env.state.phase)
        assertTrue(env.state.results.isEmpty())

        env.source.failNext = ApiException.Offline()
        env.vm.setQuery("brief")
        advanceUntilIdle()
        assertEquals(SearchPhase.Failed("brief", "You're offline."), env.state.phase)
        env.vm.retry()
        advanceUntilIdle()
        assertEquals(SearchPhase.Done("brief"), env.state.phase)
    }

    @Test fun recentSearches() = test { env ->
        env.vm.setQuery("brief")
        env.vm.rememberQuery()
        env.vm.setQuery("tour")
        env.vm.rememberQuery()
        advanceUntilIdle()
        assertEquals(listOf("tour", "brief"), env.state.recent)
        env.vm.forget("tour")
        advanceUntilIdle()
        assertEquals(listOf("brief"), env.state.recent)
        env.vm.clearRecent()
        advanceUntilIdle()
        assertTrue(env.state.recent.isEmpty())
    }

    @Test fun enterOpensThePlaceFirstThenTheFirstTask() = test { env ->
        env.vm.setQuery("inbox")
        assertEquals(PlaceKind.Inbox, (env.vm.submit() as SearchTarget.Place).place.kind)

        // Typed fast and Enter before the debounce: searches at once and opens the first task.
        env.vm.setQuery("TSK-12")
        val target = async { env.vm.submit() }
        advanceUntilIdle()
        assertEquals(SearchTarget.Task("t3"), target.await())
        assertEquals(listOf("TSK-12", "inbox"), env.state.recent)

        env.vm.setQuery("zzzz")
        val none = async { env.vm.submit() }
        advanceUntilIdle()
        assertNull(none.await())
    }

    @Test fun completingAResultWithUndo() = test { env ->
        env.vm.setQuery("brief")
        advanceUntilIdle()
        val r = env.state.results.first { it.id == "t3" }
        env.vm.setDone(r, true)
        advanceUntilIdle()
        assertTrue(env.state.results.first { it.id == "t3" }.done)
        assertEquals("Completed TSK-12", env.shown.last().text)
        env.shown.last().action!!.invoke()
        assertFalse(env.state.results.first { it.id == "t3" }.done)
        assertEquals(listOf("t3 true", "t3 false"), env.source.done)

        env.source.failNext = ApiException.Rejected("You can't edit this board.")
        env.vm.setDone(r, true)
        advanceUntilIdle()
        assertFalse(env.state.results.first { it.id == "t3" }.done)
        assertEquals("You can't edit this board.", env.shown.last().text)
    }

    @Test fun searchTextSurvivesTheAppBeingStopped() {
        val saved = SavedStateHandle()
        test(saved) { env -> env.vm.setQuery("launch"); advanceUntilIdle() }
        // A new view model with the saved state (as after Android stops the app) searches again.
        test(saved) { env ->
            assertEquals("launch", env.state.query)
            assertEquals(SearchPhase.Done("launch"), env.state.phase)
            assertEquals(listOf("launch"), env.source.searches)
        }
    }
}
