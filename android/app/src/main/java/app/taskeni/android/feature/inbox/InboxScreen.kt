package app.taskeni.android.feature.inbox

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.IconButton
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.ScaffoldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.readable
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import app.taskeni.android.feature.home.Tooltipped
import app.taskeni.android.feature.home.command
import app.taskeni.android.feature.home.handCursor
import app.taskeni.android.feature.home.listBottom
import app.taskeni.android.feature.home.motionItem
import app.taskeni.android.feature.home.pressed
import app.taskeni.android.feature.home.refreshShortcut
import app.taskeni.android.feature.home.rememberItemMotion
import app.taskeni.android.feature.home.scaffoldSides
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.isWide
import app.taskeni.android.shell.NewTaskFab
import app.taskeni.android.shell.RootTopBar

/** The Inbox tab. */
@Composable
fun InboxScreen() {
    val vm: InboxViewModel = hiltViewModel()
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    InboxContent(state, vm, onOpenTask = { nav.openTask(it) })
}

/**
 * The Inbox: tabs with counts, a search field, cards by day (Today, Yesterday, This week, Earlier),
 * paging as the end comes into view, pull to refresh, and Mark all read / Archive all in the top
 * bar's menu. On wide windows the task opens beside the list (the shell's list-detail scene).
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class, ExperimentalFoundationApi::class)
@Composable
fun InboxContent(state: InboxUiState, actions: InboxActions, onOpenTask: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val scroll = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    val list = rememberLazyListState()
    var showFilters by rememberSaveable { mutableStateOf(false) }
    var overflow by rememberSaveable { mutableStateOf(false) }
    var confirmMarkAll by rememberSaveable { mutableStateOf(false) }
    var confirmArchiveAll by rememberSaveable { mutableStateOf(false) }
    // The card whose reminder is being picked, by id so the picker survives rotation and resizing.
    var remindId by rememberSaveable { mutableStateOf<String?>(null) }
    val remindFor = remember(remindId, state.sections) { remindId?.let { id -> state.sections.firstNotNullOfOrNull { s -> s.cards.firstOrNull { it.id == id } } } }
    val searchFocus = remember { FocusRequester() }
    val motion = rememberItemMotion()

    // Back clears the search first (phones and other single-pane windows; on wide windows back
    // belongs to the task beside the list, and Escape or the clear button clear the search).
    InboxBackClearsSearch(enabled = state.query.isNotEmpty() && !isWide(), onClear = { actions.setQuery("") })

    val callbacks = remember(actions, onOpenTask) {
        InboxCardCallbacks(
            open = { card -> actions.opened(card); card.taskId?.let(onOpenTask) },
            pickReminder = { card -> remindId = card.id },
        )
    }
    val markAll = {
        if (state.unreadToMark > 20 || state.cardCount > 20) confirmMarkAll = true else actions.markAllRead()
    }
    val archiveAll = {
        if (state.cardCount > 20) confirmArchiveAll = true else actions.archiveAll()
    }

    Scaffold(
        modifier = modifier
            .nestedScroll(scroll.nestedScrollConnection)
            .refreshShortcut(actions::refresh)
            .onPreviewKeyEvent { e ->
                // Ctrl/⌘+F searches the Inbox.
                if (e.pressed && e.command && e.key == Key.F) {
                    runCatching { searchFocus.requestFocus() }
                    true
                } else false
            },
        containerColor = colors.page,
        // The keyboard is part of the bottom inset, so the list scrolls clear of it while searching.
        contentWindowInsets = ScaffoldDefaults.contentWindowInsets.union(WindowInsets.ime),
        topBar = {
            RootTopBar(
                title = "Inbox",
                scrollBehavior = scroll,
                subtitle = if (state.totalUnread > 0) "${state.totalUnread} unread" else null,
                actions = {
                    val n = state.filters.count
                    Tooltipped(if (n > 0) "Filter ($n on)" else "Filter") {
                        IconButton(onClick = { showFilters = true }, modifier = Modifier.handCursor()) {
                            BadgedBox(badge = { if (n > 0) Badge { Text("$n") } }) {
                                LucideIcon(if (n > 0) "funnel" else "list-filter", if (n > 0) "Filter, $n on" else "Filter")
                            }
                        }
                    }
                    Box {
                        Tooltipped("More") {
                            IconButton(onClick = { overflow = true }, modifier = Modifier.handCursor()) { LucideIcon("ellipsis-vertical", "More") }
                        }
                        DropdownMenu(expanded = overflow, onDismissRequest = { overflow = false }) {
                            DropdownMenuItem(
                                text = { Text("Mark all read") },
                                leadingIcon = { LucideIcon("check", null, size = 20.dp) },
                                enabled = state.unreadToMark > 0,
                                onClick = { overflow = false; markAll() },
                            )
                            val back = state.tab == InboxTab.Archive
                            DropdownMenuItem(
                                text = { Text(if (back) "Move all to Inbox (${state.cardCount})" else "Archive all (${state.cardCount})") },
                                leadingIcon = { LucideIcon(if (back) "archive-restore" else "archive", null, size = 20.dp) },
                                enabled = state.cardCount > 0,
                                onClick = { overflow = false; archiveAll() },
                            )
                        }
                    }
                },
            )
        },
        floatingActionButton = { NewTaskFab() },
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = state.refreshing && state.loaded,
            onRefresh = actions::refresh,
            modifier = Modifier.fillMaxSize().scaffoldSides(padding),
        ) {
            when {
                !state.loaded && state.error != null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    EmptyState("cloud-off", "Couldn't load your Inbox", state.error) {
                        Button(onClick = actions::refresh) { Text("Try again") }
                    }
                }
                !state.loaded -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    LoadingIndicator(Modifier.semantics { contentDescription = "Loading" })
                }
                else -> LazyColumn(
                    state = list,
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(bottom = listBottom(padding)),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    item(key = "tabs", contentType = "tabs") {
                        InboxTabs(state.tab, state.counts, actions::selectTab, Modifier.readable().fillMaxWidth())
                    }
                    item(key = "search", contentType = "search") {
                        InboxSearchField(state.query, actions::setQuery, Modifier.readable().fillMaxWidth().focusRequester(searchFocus))
                    }
                    if (state.error != null) {
                        item(key = "error", contentType = "error") { ErrorRow(state.error, Modifier.readable().fillMaxWidth()) }
                    }
                    state.sections.forEach { section ->
                        stickyHeader(key = "day-${section.day.name}", contentType = "header") {
                            Text(
                                section.day.title,
                                style = MaterialTheme.typography.labelLarge,
                                color = colors.secondary,
                                modifier = Modifier
                                    .readable()
                                    .fillMaxWidth()
                                    .background(colors.page)
                                    .padding(horizontal = Metrics.gutter + 4.dp, vertical = 10.dp)
                                    .semantics { heading() },
                            )
                        }
                        items(section.cards, key = { it.id }, contentType = { "card" }) { card ->
                            InboxCard(
                                card, actions, callbacks,
                                motionItem(motion).readable().fillMaxWidth().padding(horizontal = Metrics.gutter, vertical = 5.dp),
                            )
                        }
                    }
                    if (state.sections.isEmpty() && !state.hasMore) {
                        item(key = "empty", contentType = "empty") {
                            if (state.filtered) {
                                EmptyState("search", "Nothing matches", "Try fewer filters or another search.", Modifier.readable()) {
                                    OutlinedButton(onClick = actions::clearFilters) { Text("Clear filters") }
                                }
                            } else {
                                EmptyState(state.tab.icon, state.tab.emptyTitle, state.tab.emptyMessage, Modifier.readable())
                            }
                        }
                    }
                    if (state.hasMore) {
                        item(key = "more", contentType = "more") {
                            MoreFooter(state, actions, Modifier.readable().fillMaxWidth())
                        }
                    }
                }
            }
        }
    }

    if (showFilters) {
        InboxFiltersSheet(state.filters, state.people, state.boards, onChange = actions::setFilters, onDismiss = { showFilters = false })
    }
    if (confirmMarkAll) {
        ConfirmDialog("Mark ${state.unreadToMark} updates as read?", "Mark all read", onConfirm = actions::markAllRead, onDismiss = { confirmMarkAll = false })
    }
    if (confirmArchiveAll) {
        val back = state.tab == InboxTab.Archive
        ConfirmDialog(
            if (back) "Move ${state.cardCount} cards back to your Inbox?" else "Archive ${state.cardCount} cards?",
            if (back) "Move all to Inbox" else "Archive all",
            onConfirm = actions::archiveAll,
            onDismiss = { confirmArchiveAll = false },
        )
    }
    remindFor?.let { card ->
        RemindPicker(card.title, onPick = { actions.remind(card, it) }, onDismiss = { remindId = null })
    }
}

/** The tabs as filter chips, each with its count of unread cards (Bookmarks and Archive: all cards). */
@Composable
private fun InboxTabs(selected: InboxTab, counts: Map<InboxTab, Int>, onSelect: (InboxTab) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    // A row that keeps the selected tab in view (Archive is off-screen on phones).
    val row = rememberLazyListState(initialFirstVisibleItemIndex = (selected.ordinal - 1).coerceAtLeast(0))
    LaunchedEffect(selected) {
        val visible = row.layoutInfo.visibleItemsInfo
        val item = visible.firstOrNull { it.index == selected.ordinal }
        if (item == null || item.offset < 0 || item.offset + item.size > row.layoutInfo.viewportEndOffset) {
            row.animateScrollToItem((selected.ordinal - 1).coerceAtLeast(0))
        }
    }
    LazyRow(
        modifier,
        state = row,
        contentPadding = PaddingValues(horizontal = Metrics.gutter, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        items(InboxTab.entries, key = { it.name }, contentType = { "tab" }) { t ->
            val on = t == selected
            val n = counts[t] ?: 0
            FilterChip(
                selected = on,
                onClick = { onSelect(t) },
                label = {
                    Text(t.label)
                    if (n > 0) {
                        Spacer(Modifier.width(6.dp))
                        Text("$n", color = if (on) colors.onAccent.copy(alpha = 0.8f) else colors.secondary)
                    }
                },
                leadingIcon = { LucideIcon(t.icon, null, size = 18.dp) },
                modifier = Modifier.heightIn(min = 40.dp).handCursor(),
                colors = FilterChipDefaults.filterChipColors(
                    containerColor = colors.surface,
                    selectedContainerColor = colors.accent,
                    selectedLabelColor = colors.onAccent,
                    selectedLeadingIconColor = colors.onAccent,
                    labelColor = colors.ink,
                    iconColor = colors.secondary,
                ),
                border = if (on) null else FilterChipDefaults.filterChipBorder(enabled = true, selected = false, borderColor = colors.separator),
            )
        }
    }
}

/** "Search Inbox": task, key, board, person, update text and comment; all words must match. */
@Composable
private fun InboxSearchField(query: String, onChange: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val focus = LocalFocusManager.current
    TextField(
        value = query,
        onValueChange = onChange,
        modifier = modifier
            .padding(horizontal = Metrics.gutter, vertical = 6.dp)
            .onPreviewKeyEvent { e ->
                if (e.pressed && e.key == Key.Escape) {
                    if (query.isNotEmpty()) onChange("") else focus.clearFocus()
                    true
                } else false
            },
        placeholder = { Text("Search Inbox") },
        leadingIcon = { LucideIcon("search", null, size = 20.dp) },
        trailingIcon = if (query.isNotEmpty()) ({
            Tooltipped("Clear search") {
                IconButton(onClick = { onChange("") }, modifier = Modifier.handCursor()) { LucideIcon("x", "Clear search", size = 20.dp) }
            }
        }) else null,
        singleLine = true,
        shape = MaterialTheme.shapes.extraLarge,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        colors = TextFieldDefaults.colors(
            focusedContainerColor = colors.surface,
            unfocusedContainerColor = colors.surface,
            focusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
            unfocusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
            focusedLeadingIconColor = colors.secondary,
            unfocusedLeadingIconColor = colors.secondary,
            focusedPlaceholderColor = colors.placeholder,
            unfocusedPlaceholderColor = colors.placeholder,
        ),
    )
}

@Composable
private fun ErrorRow(message: String, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    Row(modifier.padding(horizontal = Metrics.gutter + 4.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        LucideIcon("triangle-alert", null, tint = colors.danger, size = 18.dp)
        Spacer(Modifier.width(8.dp))
        Text(message, style = MaterialTheme.typography.bodyMedium, color = colors.ink)
    }
}

/**
 * The end of the loaded Inbox: loads the next page by itself (three times), then asks with "Load
 * more"; shows the error with "Try again" when a page fails.
 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun MoreFooter(state: InboxUiState, actions: InboxActions, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    Box(modifier.heightIn(min = 72.dp).padding(16.dp), contentAlignment = Alignment.Center) {
        when {
            state.moreError != null -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text("Couldn't load more. ${state.moreError}", style = MaterialTheme.typography.bodyMedium, color = colors.danger)
                Spacer(Modifier.width(8.dp))
                FilledTonalButton(onClick = { actions.loadMore(auto = false) }) { Text("Try again") }
            }
            state.loadingMore -> LoadingIndicator(Modifier.semantics { contentDescription = "Loading more" })
            state.autoLoad -> {
                LoadingIndicator(Modifier.semantics { contentDescription = "Loading more" })
                LaunchedEffect(state.loadingMore) { actions.loadMore(auto = true) }
            }
            else -> FilledTonalButton(onClick = { actions.loadMore(auto = false) }) { Text("Load more") }
        }
    }
}

/**
 * Back (predictive back gesture, back button, Esc on some keyboards) clears the Inbox search before
 * it leaves the page.
 */
@Composable
private fun InboxBackClearsSearch(enabled: Boolean, onClear: () -> Unit) {
    val back = rememberNavigationEventState(currentInfo = NavigationEventInfo.None)
    NavigationBackHandler(state = back, isBackEnabled = enabled, onBackCompleted = onClear)
}
