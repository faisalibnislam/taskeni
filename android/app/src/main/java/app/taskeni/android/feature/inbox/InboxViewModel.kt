package app.taskeni.android.feature.inbox

import androidx.compose.runtime.Immutable
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.UserMessages
import app.taskeni.android.data.userText
import app.taskeni.android.model.InboxPage
import app.taskeni.android.network.ApiException
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import javax.inject.Inject

/** Everything the Inbox draws. */
@Immutable
data class InboxUiState(
    /** The Inbox has been loaded at least once (from the cache or the server). */
    val loaded: Boolean = false,
    /** Why the last refresh failed. */
    val error: String? = null,
    val refreshing: Boolean = false,
    val tab: InboxTab = InboxTab.All,
    val filters: InboxFilters = InboxFilters(),
    val query: String = "",
    /** Filters or a search narrow the list. */
    val filtered: Boolean = false,
    val sections: List<InboxSection> = emptyList(),
    val counts: Map<InboxTab, Int> = emptyMap(),
    val people: List<InboxOption> = emptyList(),
    val boards: List<InboxOption> = emptyList(),
    /** What Mark all read would mark (on All with nothing filtered, rows not loaded yet too). */
    val unreadToMark: Int = 0,
    val cardCount: Int = 0,
    /** Unread updates in the whole Inbox (the subtitle). */
    val totalUnread: Int = 0,
    val hasMore: Boolean = false,
    val loadingMore: Boolean = false,
    val moreError: String? = null,
    /** False after three pages loaded by scrolling: then a "Load more" button asks first. */
    val autoLoad: Boolean = true,
)

/** What the Inbox's controls do. The view model implements it; tests record calls. */
interface InboxActions {
    fun selectTab(tab: InboxTab)
    fun setQuery(query: String)
    fun setFilters(filters: InboxFilters)
    fun clearFilters()
    fun refresh()
    fun loadMore(auto: Boolean)
    /** Marks the card's unread updates read (the screen then opens the task). */
    fun opened(card: InboxCardModel)
    fun toggleRead(card: InboxCardModel)
    fun archive(card: InboxCardModel)
    fun bookmark(card: InboxCardModel)
    fun markDone(card: InboxCardModel)
    fun remind(card: InboxCardModel, atMillis: Long)
    fun cancelReminder(card: InboxCardModel)
    fun like(update: InboxUpdateModel)
    fun toggleExpanded(card: InboxCardModel)
    fun markAllRead()
    fun archiveAll()
}

private data class Flags(
    val error: String? = null,
    val refreshing: Boolean = false,
    val loadingMore: Boolean = false,
    val moreError: String? = null,
    val autoPages: Int = 0,
)

private data class Derived(
    val loaded: Boolean,
    val page: InboxPage?,
    val list: InboxList,
    val base: InboxBase,
    val sections: List<InboxSection>,
)

private data class Choice(val tab: InboxTab, val filters: InboxFilters, val words: List<String>, val expanded: Set<String>)

@OptIn(FlowPreview::class)
@HiltViewModel
class InboxViewModel @Inject constructor(
    private val source: InboxSource,
    private val messages: UserMessages,
    /** Keeps the tab and search text when Android stops the app in the background. */
    private val saved: SavedStateHandle = SavedStateHandle(),
) : ViewModel(), InboxActions {
    /** The clock and zone (tests set them). */
    internal var now: () -> Instant = Instant::now
    internal var zone: () -> ZoneId = ZoneId::systemDefault

    private val tab = MutableStateFlow(saved.get<String>(TAB_KEY)?.let { n -> InboxTab.entries.firstOrNull { it.name == n } } ?: InboxTab.All)
    private val filters = MutableStateFlow(InboxFilters())
    private val query = MutableStateFlow(saved.get<String>(QUERY_KEY).orEmpty())
    private val expanded = MutableStateFlow(emptySet<String>())
    private val flags = MutableStateFlow(Flags())

    /** The search words, 150 ms after typing stops (as iOS). */
    private val words = query.map { InboxModel.words(it) }.distinctUntilChanged().debounce(150)

    private var current: Derived? = null

    private val choice = combine(tab, filters, words, expanded) { t, f, w, e -> Choice(t, f, w, e) }

    private val derived = combine(source.page, choice) { page, c ->
        val list = InboxModel.list(page?.items.orEmpty(), c.tab, c.filters, c.words)
        val base = InboxModel.base(page)
        val instant = now()
        val z = zone()
        Derived(page != null, page, list, base, InboxModel.sections(list, base, c.expanded, c.tab, todayIn(z, instant), instant, z))
            .also { current = it }
    }

    val state: StateFlow<InboxUiState> = combine(derived, flags, tab, filters, query) { d, fl, t, f, q ->
        val filtered = f.count > 0 || q.isNotBlank()
        val everything = t == InboxTab.All && !filtered
        InboxUiState(
            loaded = d.loaded,
            error = fl.error,
            refreshing = fl.refreshing,
            tab = t,
            filters = f,
            query = q,
            filtered = filtered,
            sections = d.sections,
            counts = d.base.counts,
            people = d.base.people,
            boards = d.base.boards,
            unreadToMark = if (everything) maxOf(d.list.loadedUnread, d.page?.unread ?: 0) else d.list.loadedUnread,
            cardCount = d.list.groups.size,
            totalUnread = d.page?.unread ?: 0,
            hasMore = d.page?.next != null,
            loadingMore = fl.loadingMore,
            moreError = fl.moreError,
            autoLoad = fl.autoPages < AUTO_PAGES,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), InboxUiState())

    init {
        refresh()
    }

    // ---- Tabs, search and filters ----

    override fun selectTab(tab: InboxTab) {
        this.tab.value = tab
        saved[TAB_KEY] = tab.name
        flags.update { it.copy(autoPages = 0) }
    }

    override fun setQuery(query: String) {
        this.query.value = query
        saved[QUERY_KEY] = query
    }

    override fun setFilters(filters: InboxFilters) {
        this.filters.value = filters
        flags.update { it.copy(autoPages = 0) }
    }

    override fun clearFilters() {
        filters.value = InboxFilters()
        setQuery("")
    }

    // ---- Loading ----

    override fun refresh() {
        if (flags.value.refreshing) return
        flags.update { it.copy(refreshing = true) }
        viewModelScope.launch {
            try {
                source.refresh()
                flags.update { it.copy(error = null, refreshing = false, moreError = null, autoPages = 0) }
            } catch (e: ApiException) {
                flags.update { it.copy(error = e.userText(), refreshing = false) }
            }
        }
    }

    override fun loadMore(auto: Boolean) {
        val f = flags.value
        if (f.loadingMore || current?.page?.next == null) return
        if (auto && (f.autoPages >= AUTO_PAGES || f.moreError != null)) return
        flags.update { it.copy(loadingMore = true, moreError = null) }
        viewModelScope.launch {
            try {
                source.loadMore()
                flags.update { it.copy(loadingMore = false, autoPages = if (auto) it.autoPages + 1 else 0) }
            } catch (e: ApiException) {
                flags.update { it.copy(loadingMore = false, moreError = e.userText()) }
            }
        }
    }

    // ---- A card ----

    override fun opened(card: InboxCardModel) {
        if (card.unreadIds.isEmpty()) return
        launchSafely { source.setRead(card.unreadIds, true) }
    }

    /** Unread: every update read. Read: the newest one unread again. Both with Undo. */
    override fun toggleRead(card: InboxCardModel) = launchSafely {
        if (card.unread) {
            val ids = card.unreadIds
            source.setRead(ids, true)
            messages.show("Marked read", "Undo") { undo { source.setRead(ids, false) } }
        } else {
            val ids = listOf(card.newestId)
            source.setRead(ids, false)
            messages.show("Marked unread", "Undo") { undo { source.setRead(ids, true) } }
        }
    }

    /** Archive (on the Archive tab, move back to the Inbox), with Undo restoring the rows as they were. */
    override fun archive(card: InboxCardModel) = launchSafely {
        val back = card.archived
        val ids = card.itemIds
        val unread = card.unreadIds
        source.setArchived(ids, !back)
        messages.show(if (back) "Moved back to your Inbox" else "Archived", "Undo") { undo { restore(ids, archived = back, unread = unread) } }
    }

    override fun bookmark(card: InboxCardModel) = launchSafely {
        source.setBookmarked(card.itemIds, !card.bookmarked)
    }

    override fun markDone(card: InboxCardModel) {
        val taskId = card.taskId ?: return
        launchSafely {
            source.setDone(taskId, true)
            messages.show("Completed ${card.taskKey ?: card.title}", "Undo") { undo { source.setDone(taskId, false) } }
        }
    }

    override fun remind(card: InboxCardModel, atMillis: Long) {
        val taskId = card.taskId ?: return
        launchSafely {
            val r = source.remind(taskId, atMillis)
            messages.show("Reminder set for ${InboxModel.reminderText(r.at, zone())}", "Undo") { undo { source.cancelReminder(r.id) } }
        }
    }

    override fun cancelReminder(card: InboxCardModel) {
        val id = card.reminderId ?: return
        launchSafely {
            source.cancelReminder(id)
            messages.show("Reminder cancelled")
        }
    }

    override fun like(update: InboxUpdateModel) {
        val c = update.comment ?: return
        launchSafely { source.likeComment(c.id, !c.liked) }
    }

    override fun toggleExpanded(card: InboxCardModel) {
        expanded.update { if (card.id in it) it - card.id else it + card.id }
    }

    // ---- Every card shown ----

    /**
     * Marks the cards shown read. On All with nothing filtered it also reaches rows not loaded yet
     * (the server's `all`), and Undo turns back exactly the rows the server changed that were unread.
     */
    override fun markAllRead() {
        val d = current ?: return
        val everything = tab.value == InboxTab.All && filters.value.count == 0 && query.value.isBlank()
        launchSafely {
            if (everything) {
                val before = d.page?.items.orEmpty()
                val n = maxOf(before.count { !it.read && !it.archived }, d.page?.unread ?: 0)
                val result = source.markAllRead()
                val restore = InboxModel.undoMarkAll(result.ids, before)
                messages.show(if (n == 1) "1 marked read" else "$n marked read", "Undo") { undo { if (restore.isNotEmpty()) source.setRead(restore, false) } }
            } else {
                val ids = d.list.groups.flatMap { g -> g.items.filter { !it.read }.map { it.id } }
                if (ids.isEmpty()) return@launchSafely
                source.setRead(ids, true)
                messages.show(if (ids.size == 1) "1 marked read" else "${ids.size} marked read", "Undo") { undo { source.setRead(ids, false) } }
            }
        }
    }

    /** Archives (on the Archive tab, moves back) every card shown, with Undo. */
    override fun archiveAll() {
        val d = current ?: return
        val back = tab.value == InboxTab.Archive
        val groups = d.list.groups
        if (groups.isEmpty()) return
        val ids = groups.flatMap { g -> g.items.map { it.id } }
        val unread = groups.flatMap { g -> g.items.filter { !it.read }.map { it.id } }
        launchSafely {
            source.setArchived(ids, !back)
            val text = when {
                back -> "Moved back to your Inbox"
                groups.size == 1 -> "Archived"
                else -> "${groups.size} archived"
            }
            messages.show(text, "Undo") { undo { restore(ids, archived = back, unread = unread) } }
        }
    }

    // ---- Helpers ----

    /** Puts rows back: archived as they were, and unread again where they were unread. */
    private suspend fun restore(ids: List<String>, archived: Boolean, unread: List<String>) {
        source.setArchived(ids, archived)
        if (unread.isNotEmpty()) source.setRead(unread, false)
    }

    private fun launchSafely(block: suspend () -> Unit) {
        viewModelScope.launch {
            try {
                block()
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    private suspend fun undo(block: suspend () -> Unit) {
        try {
            block()
        } catch (e: ApiException) {
            messages.error(e)
        }
    }

    companion object {
        /** Pages loaded by scrolling before "Load more" asks. */
        const val AUTO_PAGES = 3
        private const val TAB_KEY = "inbox.tab"
        private const val QUERY_KEY = "inbox.query"
    }
}
