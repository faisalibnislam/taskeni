package app.taskeni.android.feature.boards

import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.feature.board.BoardTestGraph
import app.taskeni.android.model.BoardsData
import app.taskeni.android.model.BoardsEntry
import app.taskeni.android.model.BoardSummary
import app.taskeni.android.model.Category
import app.taskeni.android.model.HomeData
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.LocalDate

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36])
class BoardsViewModelTest {
    private val main = UnconfinedTestDispatcher()
    private lateinit var g: BoardTestGraph

    @Before fun setUp() {
        Dispatchers.setMain(main)
        g = BoardTestGraph(ApplicationProvider.getApplicationContext(), LocalDate.of(2026, 11, 23))
    }

    @After fun tearDown() = Dispatchers.resetMain()

    @Test fun starredFirstThenAllBoardsByName() = runTest(main) {
        g.start()
        val vm = BoardsViewModel(g.home, g.boards, g.messages)
        val s = vm.state.first { it.loaded && it.sections.size == 2 }
        assertEquals(listOf("Starred", "All boards"), s.sections.map { it.title })
        assertEquals(listOf("Marketing"), s.sections[0].boards.map { it.name })
        assertEquals(listOf("Operations", "Website"), s.sections[1].boards.map { it.name })
        val ops = s.sections[1].boards.first()
        assertTrue(ops.private)
        assertTrue(ops.hasCounts)
        assertEquals(4, ops.open)
        assertEquals(2, ops.overdue)
    }

    @Test fun searchFiltersAndStarringMovesABoard() = runTest(main) {
        g.start()
        val vm = BoardsViewModel(g.home, g.boards, g.messages)
        val collector = launch { vm.state.collect {} }
        vm.state.first { it.loaded && it.count == 3 }
        vm.setQuery("web")
        var s = vm.state.first { it.query == "web" }
        assertEquals(listOf("Website"), s.sections.flatMap { it.boards }.map { it.name })
        assertNull(s.sections.single().title)
        vm.setQuery("")
        vm.setStarred("b_website", true)
        s = vm.state.first { st -> st.query.isEmpty() && st.sections.firstOrNull()?.boards?.size == 2 }
        assertEquals(setOf("Marketing", "Website"), s.sections[0].boards.map { it.name }.toSet())
        assertTrue("b_website" in g.demo.boards().boards.filter { it.starred }.map { it.id })
        collector.cancel()
    }

    @Test fun categoriesGroupTheRest() {
        val home = HomeData(
            today = "2026-11-23",
            boards = listOf(
                BoardSummary("a", "Zeta", categoryId = "c1", open = 2, done = 1),
                BoardSummary("b", "Alpha", categoryId = "c1"),
                BoardSummary("c", "Beta", category = "Clients"),
                BoardSummary("d", "Loose"),
                BoardSummary("e", "Starred one", starred = true, starOrder = 2.0),
                BoardSummary("f", "Another star", starred = true, starOrder = 1.0),
            ),
            categories = listOf(Category("c1", "Teams")),
        )
        val boards = BoardsData(boards = listOf(BoardsEntry("g", "Only listed")))
        val sections = BoardsDirectory.sections(BoardsDirectory.items(home, boards), "")
        assertEquals(listOf("Starred", "Clients", "Teams", "Other boards"), sections.map { it.title })
        assertEquals(listOf("Another star", "Starred one"), sections[0].boards.map { it.name })
        assertEquals(listOf("Alpha", "Zeta"), sections[2].boards.map { it.name })
        assertEquals(listOf("Loose", "Only listed"), sections[3].boards.map { it.name })
        assertEquals(3, sections[2].boards[1].total)
    }
}
