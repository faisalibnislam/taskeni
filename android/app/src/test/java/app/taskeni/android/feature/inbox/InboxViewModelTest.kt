package app.taskeni.android.feature.inbox

import androidx.lifecycle.SavedStateHandle
import app.taskeni.android.data.DemoApi
import app.taskeni.android.data.UserMessage
import app.taskeni.android.data.UserMessages
import app.taskeni.android.network.ApiException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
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
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class InboxViewModelTest {
    private class Env(val source: FakeInboxSource, val vm: InboxViewModel, val shown: MutableList<UserMessage>) {
        val state get() = vm.state.value
        fun card(id: String) = state.sections.flatMap { it.cards }.first { it.id == id }
    }

    private val main = UnconfinedTestDispatcher()

    @Before fun setUp() = Dispatchers.setMain(main)

    @After fun tearDown() = Dispatchers.resetMain()

    private fun test(pageSize: Int = 60, failFirst: ApiException? = null, saved: SavedStateHandle = SavedStateHandle(), block: suspend TestScope.(Env) -> Unit) = runTest(main) {
        run {
            val source = FakeInboxSource(DemoApi(), pageSize).apply { failNext = failFirst }
            val messages = UserMessages()
            val shown = mutableListOf<UserMessage>()
            backgroundScope.launch { messages.messages.collect { shown += it } }
            val vm = InboxViewModel(source, messages, saved)
            backgroundScope.launch { vm.state.collect {} }
            advanceUntilIdle()
            block(Env(source, vm, shown))
        }
    }

    @Test fun loadsOnStartWithDaySectionsAndCounts() = test { env ->
        val s = env.state
        assertTrue(s.loaded)
        assertNull(s.error)
        assertEquals(3, s.counts[InboxTab.All])
        assertEquals(3, s.totalUnread)
        assertEquals(InboxDay.Today, s.sections.first().day)
        assertEquals(listOf("t3", "t6", "t5"), s.sections.first().cards.map { it.id })
        assertEquals(3, s.unreadToMark)
        assertFalse(s.hasMore)
    }

    @Test fun tabsAndDebouncedSearch() = test { env ->
        env.vm.selectTab(InboxTab.Mentioned)
        advanceUntilIdle()
        assertEquals(listOf("t3"), env.state.sections.flatMap { it.cards }.map { it.id })

        env.vm.selectTab(InboxTab.All)
        env.vm.setQuery("tour")
        advanceTimeBy(100)
        assertEquals(5, env.state.cardCount) // not yet: 150 ms debounce
        assertTrue(env.state.filtered)
        advanceUntilIdle()
        assertEquals(listOf("t6"), env.state.sections.flatMap { it.cards }.map { it.id })

        env.vm.clearFilters()
        advanceUntilIdle()
        assertEquals(5, env.state.cardCount)
    }

    @Test fun filtersNarrowAndCountTowardsMarkAll() = test { env ->
        env.vm.setFilters(InboxFilters(unreadOnly = true, kinds = setOf("comment")))
        advanceUntilIdle()
        assertEquals(listOf("t5"), env.state.sections.flatMap { it.cards }.map { it.id })
        assertEquals(1, env.state.unreadToMark)
    }

    @Test fun toggleReadWithUndo() = test { env ->
        env.vm.toggleRead(env.card("t3"))
        advanceUntilIdle()
        assertEquals("setRead [n1] true", env.source.calls.last())
        assertFalse(env.card("t3").unread)
        val msg = env.shown.last()
        assertEquals("Marked read", msg.text)
        assertEquals("Undo", msg.actionLabel)
        msg.action!!.invoke()
        assertEquals("setRead [n1] false", env.source.calls.last())
        assertTrue(env.card("t3").unread)

        // A read card: only its newest update goes back to unread.
        env.vm.toggleRead(env.card("t14"))
        advanceUntilIdle()
        assertEquals("setRead [n6] false", env.source.calls.last())
        assertEquals("Marked unread", env.shown.last().text)
    }

    @Test fun archiveWithUndoRestoresReadState() = test { env ->
        env.vm.archive(env.card("t3"))
        advanceUntilIdle()
        assertEquals("setArchived [n1] true", env.source.calls.last())
        assertTrue(env.state.sections.flatMap { it.cards }.none { it.id == "t3" })
        assertEquals("Archived", env.shown.last().text)
        env.shown.last().action!!.invoke()
        advanceUntilIdle()
        assertEquals(listOf("setArchived [n1] false", "setRead [n1] false"), env.source.calls.takeLast(2))
        assertTrue(env.card("t3").unread)

        // From the Archive tab it moves back.
        env.vm.archive(env.card("t5"))
        env.vm.selectTab(InboxTab.Archive)
        advanceUntilIdle()
        val archived = env.card("t5")
        assertTrue(archived.archived)
        env.vm.archive(archived)
        advanceUntilIdle()
        assertEquals("setArchived [n3] false", env.source.calls.last())
        assertEquals("Moved back to your Inbox", env.shown.last().text)
    }

    @Test fun markAllReadUndoTurnsBackExactlyTheRowsThatWereUnread() = test { env ->
        env.vm.markAllRead()
        advanceUntilIdle()
        assertEquals("markAllRead", env.source.calls.last())
        assertEquals(0, env.state.unreadToMark)
        assertEquals("3 marked read", env.shown.last().text)
        env.shown.last().action!!.invoke()
        // The demo server reports every row it touched; only the three unread ones come back.
        assertEquals("setRead [n1, n2, n3] false", env.source.calls.last())
    }

    @Test fun markAllReadOnAFilteredTabMarksOnlyWhatIsShown() = test { env ->
        env.vm.selectTab(InboxTab.Assigned)
        advanceUntilIdle()
        env.vm.markAllRead()
        advanceUntilIdle()
        assertEquals("setRead [n2] true", env.source.calls.last())
        assertEquals("1 marked read", env.shown.last().text)
    }

    @Test fun archiveAllWithUndo() = test { env ->
        env.vm.archiveAll()
        advanceUntilIdle()
        assertEquals(0, env.state.cardCount)
        assertEquals("5 archived", env.shown.last().text)
        env.shown.last().action!!.invoke()
        advanceUntilIdle()
        assertEquals(5, env.state.cardCount)
        assertEquals(3, env.state.counts[InboxTab.All])
    }

    @Test fun bookmarkLikeRemindAndDone() = test { env ->
        env.vm.bookmark(env.card("t3"))
        advanceUntilIdle()
        assertTrue(env.card("t3").bookmarked)

        val update = env.card("t3").updates.first()
        env.vm.like(update)
        advanceUntilIdle()
        assertEquals("like c31 true", env.source.calls.last())
        val liked = env.card("t3").updates.first().comment!!
        assertTrue(liked.liked)
        assertEquals(2, liked.likes)

        env.vm.remind(env.card("t6"), System.currentTimeMillis() + 3_600_000)
        advanceUntilIdle()
        assertNotNull(env.card("t6").reminderText)
        assertTrue(env.shown.last().text.startsWith("Reminder set for "))
        env.vm.cancelReminder(env.card("t6"))
        advanceUntilIdle()
        assertNull(env.card("t6").reminderText)

        env.vm.markDone(env.card("t6"))
        advanceUntilIdle()
        assertEquals("done t6 true", env.source.calls.last())
        assertEquals("Completed TSK-20", env.shown.last().text)
        env.shown.last().action!!.invoke()
        assertEquals("done t6 false", env.source.calls.last())
    }

    @Test fun openingMarksTheCardRead() = test { env ->
        env.vm.opened(env.card("t6"))
        advanceUntilIdle()
        assertEquals("setRead [n2] true", env.source.calls.last())
        val before = env.source.calls.size
        env.vm.opened(env.card("t6")) // already read: nothing sent
        advanceUntilIdle()
        assertEquals(before, env.source.calls.size)
    }

    @Test fun pagesLoadThenAsk() = test(pageSize = 2) { env ->
        assertTrue(env.state.hasMore)
        assertEquals(2, env.state.cardCount)
        env.vm.loadMore(auto = true)
        advanceUntilIdle()
        env.vm.loadMore(auto = true)
        advanceUntilIdle()
        assertFalse(env.state.hasMore)
        assertEquals(5, env.state.cardCount)
        assertEquals(2, env.source.calls.count { it == "loadMore" })
    }

    @Test fun pagingErrorShowsAndRetries() = test(pageSize = 2) { env ->
        env.source.failNext = ApiException.Offline()
        env.vm.loadMore(auto = true)
        advanceUntilIdle()
        assertEquals("You're offline.", env.state.moreError)
        env.vm.loadMore(auto = true) // no automatic retry after an error
        advanceUntilIdle()
        assertEquals(1, env.source.calls.count { it == "loadMore" })
        env.vm.loadMore(auto = false)
        advanceUntilIdle()
        assertNull(env.state.moreError)
        assertEquals(2, env.source.calls.count { it == "loadMore" })
    }

    @Test fun firstLoadErrorThenRetry() = test(failFirst = ApiException.Offline()) { env ->
        assertFalse(env.state.loaded)
        assertEquals("You're offline.", env.state.error)
        env.vm.refresh()
        advanceUntilIdle()
        assertTrue(env.state.loaded)
        assertNull(env.state.error)
    }

    @Test fun failedEditShowsTheError() = test { env ->
        env.source.failNext = ApiException.Rejected("No access to that board.")
        env.vm.bookmark(env.card("t3"))
        advanceUntilIdle()
        assertEquals("No access to that board.", env.shown.last().text)
    }

    @Test fun tabAndSearchSurviveTheAppBeingStopped() {
        val saved = SavedStateHandle()
        test(saved = saved) { env ->
            env.vm.selectTab(InboxTab.Mentioned)
            env.vm.setQuery("brief")
            advanceUntilIdle()
        }
        test(saved = saved) { env ->
            assertEquals(InboxTab.Mentioned, env.state.tab)
            assertEquals("brief", env.state.query)
            assertEquals(listOf("t3"), env.state.sections.flatMap { it.cards }.map { it.id })
        }
    }
}
