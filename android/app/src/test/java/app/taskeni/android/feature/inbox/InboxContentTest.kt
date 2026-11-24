package app.taskeni.android.feature.inbox

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.test.withKeyDown
import app.taskeni.android.feature.home.FormFactors
import app.taskeni.android.feature.home.pressBack
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isPopup
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.unit.Density
import androidx.navigation3.runtime.NavKey
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.Reminder
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.Navigator
import app.taskeni.android.shell.Tab
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

/** A navigator that records where screens asked to go. */
class TestNavigator : Navigator {
    val visited = mutableListOf<String>()
    override val currentTab: Tab = Tab.Inbox
    override fun select(tab: Tab) { visited += "tab:${tab.name}" }
    override fun push(key: NavKey) { visited += "push:$key" }
    override fun back() { visited += "back" }
    override fun openTask(id: String) { visited += "task:$id" }
    override fun openBoard(id: String, name: String?, view: String?) { visited += "board:$id" }
    override fun openSettings(page: String?) { visited += "settings:${page ?: ""}" }
    override fun quickAdd(boardId: String?, listId: String?, text: String?) { visited += "quickAdd" }
    override fun openPath(path: String) { visited += "path:$path" }
}

/** Records the Inbox's actions. */
class RecordingInboxActions : InboxActions {
    val calls = mutableListOf<String>()
    override fun selectTab(tab: InboxTab) { calls += "tab ${tab.name}" }
    override fun setQuery(query: String) { calls += "query $query" }
    override fun setFilters(filters: InboxFilters) { calls += "filters $filters" }
    override fun clearFilters() { calls += "clearFilters" }
    override fun refresh() { calls += "refresh" }
    override fun loadMore(auto: Boolean) { calls += "loadMore $auto" }
    override fun opened(card: InboxCardModel) { calls += "opened ${card.id}" }
    override fun toggleRead(card: InboxCardModel) { calls += "toggleRead ${card.id}" }
    override fun archive(card: InboxCardModel) { calls += "archive ${card.id}" }
    override fun bookmark(card: InboxCardModel) { calls += "bookmark ${card.id}" }
    override fun markDone(card: InboxCardModel) { calls += "markDone ${card.id}" }
    override fun remind(card: InboxCardModel, atMillis: Long) { calls += "remind ${card.id}" }
    override fun cancelReminder(card: InboxCardModel) { calls += "cancelReminder ${card.id}" }
    override fun like(update: InboxUpdateModel) { calls += "like ${update.id}" }
    override fun toggleExpanded(card: InboxCardModel) { calls += "expand ${card.id}" }
    override fun markAllRead() { calls += "markAllRead" }
    override fun archiveAll() { calls += "archiveAll" }
}

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class InboxContentTest {
    @get:Rule val compose = createComposeRule()

    private val zone = ZoneId.systemDefault()
    private val now: Instant = ZonedDateTime.now(zone).withHour(14).withMinute(0).toInstant()
    private val actions = RecordingInboxActions()
    private val nav = TestNavigator()

    private fun state(tab: InboxTab = InboxTab.All, filters: InboxFilters = InboxFilters()): InboxUiState {
        val items = InboxFixtures.items(now.toEpochMilli().toDouble())
        val page = InboxPage(unread = 3, items = items, reminders = listOf(Reminder("r1", "t6", now.toEpochMilli() + 3 * 3_600_000.0)))
        val list = InboxModel.list(items, tab, filters)
        val base = InboxModel.base(page)
        return InboxUiState(
            loaded = true, tab = tab, filters = filters, filtered = filters.count > 0,
            sections = InboxModel.sections(list, base, emptySet(), tab, todayIn(zone, now), now, zone),
            counts = base.counts, people = base.people, boards = base.boards,
            unreadToMark = list.loadedUnread, cardCount = list.groups.size, totalUnread = 3,
        )
    }

    private fun show(state: InboxUiState, appearance: Appearance = Appearance.Light, fontScale: Float? = null) {
        compose.setContent {
            Wrap(appearance, fontScale) {
                InboxContent(state, actions, onOpenTask = { nav.openTask(it) })
            }
        }
    }

    @Composable
    private fun Wrap(appearance: Appearance, fontScale: Float?, content: @Composable () -> Unit) {
        val density = LocalDensity.current
        CompositionLocalProvider(
            LocalNavigator provides nav,
            LocalDensity provides if (fontScale != null) Density(density.density, fontScale) else density,
        ) {
            TaskeniTheme(appearance) { content() }
        }
    }

    // ---- Screenshots ----

    @Test fun phoneLight() { show(state()); compose.onNodeWithText("Write the launch brief").assertIsDisplayed(); compose.captureScreen("inbox/inbox-phone-light") }

    @Test fun phoneDark() { show(state(), Appearance.Dark); compose.captureScreen("inbox/inbox-phone-dark") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletLight() { show(state()); compose.captureScreen("inbox/inbox-tablet-light") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletDark() { show(state(), Appearance.Dark); compose.captureScreen("inbox/inbox-tablet-dark") }

    @Test fun phoneLargeText() { show(state(), fontScale = 2f); compose.captureScreen("inbox/inbox-phone-font200") }

    @Test fun emptyTab() {
        show(state(InboxTab.Archive))
        compose.onNodeWithText("Nothing archived").assertIsDisplayed()
        compose.onNodeWithText("Archive cards you've dealt with. New updates bring them back.").assertIsDisplayed()
        compose.captureScreen("inbox/inbox-phone-empty-archive")
    }

    @Test fun nothingMatches() {
        show(state(filters = InboxFilters(board = "nope")))
        compose.onNodeWithText("Nothing matches").assertIsDisplayed()
        compose.onNodeWithText("Clear filters").performClick()
        assertEquals("clearFilters", actions.calls.last())
    }

    @Test fun loadingAndError() {
        show(InboxUiState(loaded = false, error = "You're offline."))
        compose.onNodeWithText("Couldn't load your Inbox").assertIsDisplayed()
        compose.onNodeWithText("Try again").performClick()
        assertEquals("refresh", actions.calls.last())
    }

    // ---- Behaviour ----

    @Test fun tappingACardMarksItReadAndOpensTheTask() {
        show(state())
        compose.onNodeWithText("Write the launch brief").performClick()
        assertEquals("opened t3", actions.calls.last())
        assertEquals("task:t3", nav.visited.last())
    }

    @Test fun cardMenuActions() {
        show(state())
        compose.onNodeWithContentDescription("More for Record the product tour").performClick()
        compose.onNode(hasText("Mark done") and hasAnyAncestor(isPopup())).assertIsDisplayed()
        compose.onNode(hasText("Archive") and hasAnyAncestor(isPopup())).performClick()
        assertEquals("archive t6", actions.calls.last())

        compose.onNodeWithContentDescription("More for Record the product tour").performClick()
        compose.onNode(hasText("Change reminder") and hasAnyAncestor(isPopup())).performClick()
        compose.onNode(hasText("Cancel reminder") and hasAnyAncestor(isPopup())).performClick()
        assertEquals("cancelReminder t6", actions.calls.last())
    }

    @Test fun talkBackGetsEveryActionOnTheCard() {
        show(state())
        val node = compose.onAllNodesWithText("Write the launch brief").onFirst().fetchSemanticsNode()
        // The heading merges up to the clickable row that carries the custom actions.
        var n = node
        while (n.config.getOrNull(SemanticsActions.CustomActions) == null && n.parent != null) n = n.parent!!
        val labels = n.config[SemanticsActions.CustomActions].map { it.label }
        assertTrue(labels.containsAll(listOf("Open", "Mark as read", "Archive", "Bookmark", "Mark done", "Remind me tomorrow morning")))
    }

    @Test fun likeAndExpandAndTabs() {
        show(state())
        compose.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(hasContentDescription("Unlike"))
        compose.onNode(hasContentDescription("Unlike")).performClick()
        assertEquals("like n3", actions.calls.last())
        compose.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToIndex(0)
        compose.onNodeWithText("Mentioned").performClick()
        assertEquals("tab Mentioned", actions.calls.last())
    }

    @Test fun markAllReadFromTheMenu() {
        show(state())
        compose.onNodeWithContentDescription("More").performClick()
        compose.onNodeWithText("Mark all read").performClick()
        assertEquals("markAllRead", actions.calls.last())
    }

    // ---- Adaptive behaviour ----

    @Config(qualifiers = FormFactors.FOLDABLE)
    @Test fun foldableLight() { show(state()); compose.captureScreen("inbox/inbox-foldable-light") }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopLight() { show(state()); compose.captureScreen("inbox/inbox-desktop-light") }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopDark() { show(state(), Appearance.Dark); compose.captureScreen("inbox/inbox-desktop-dark") }

    /** Scrolled to the end on a phone: the last card clears the New task button. */
    @Test fun phoneEndClearsTheFab() {
        show(state())
        repeat(6) { compose.onAllNodes(hasScrollToNodeAction()).onFirst().performTouchInput { swipeUp() } }
        compose.captureScreen("inbox/inbox-phone-end")
    }

    @Test fun backClearsTheSearchOnPhones() {
        show(state().copy(query = "brief"))
        compose.pressBack()
        assertEquals("query ", actions.calls.last())
    }

    @Test fun backWithoutASearchIsLeftToTheApp() {
        show(state())
        compose.pressBack()
        assertTrue(actions.calls.none { it.startsWith("query") })
    }

    @Config(qualifiers = Windows.TABLET)
    @Test fun backBelongsToTheTaskPaneOnWideWindows() {
        show(state().copy(query = "brief"))
        compose.pressBack()
        assertTrue(actions.calls.none { it.startsWith("query") })
    }

    @OptIn(ExperimentalTestApi::class)
    @Test fun keyboardShortcuts() {
        show(state())
        val search = compose.onNode(hasSetTextAction())
        search.performSemanticsAction(SemanticsActions.RequestFocus)
        search.performKeyInput { pressKey(Key.F5) }
        assertEquals("refresh", actions.calls.last())
        search.performKeyInput { withKeyDown(Key.CtrlLeft) { pressKey(Key.R) } }
        assertEquals(2, actions.calls.count { it == "refresh" })
    }

    @Test fun overflowMenuSurvivesRecreation() {
        val restore = StateRestorationTester(compose)
        restore.setContent { Wrap(Appearance.Light, null) { InboxContent(state(), actions, onOpenTask = {}) } }
        compose.onNodeWithContentDescription("More").performClick()
        compose.onNodeWithText("Mark all read").assertIsDisplayed()
        restore.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("Mark all read").assertIsDisplayed()
    }

    @Test fun iconButtonsHaveTooltips() {
        show(state())
        compose.onNodeWithContentDescription("Filter").performTouchInput { longClick() }
        compose.onNode(hasText("Filter") and hasAnyAncestor(isPopup())).assertIsDisplayed()
    }

    @Test fun reminderPillCancels() {
        show(state())
        compose.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(hasContentDescription("Cancel reminder"))
        compose.onNodeWithContentDescription("Cancel reminder").performSemanticsAction(SemanticsActions.OnClick)
        assertEquals("cancelReminder t6", actions.calls.last())
    }
}
