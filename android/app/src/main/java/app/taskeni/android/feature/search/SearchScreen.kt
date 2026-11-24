package app.taskeni.android.feature.search

import android.content.res.Configuration
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconButton
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.ScaffoldDefaults
import androidx.compose.material3.SearchBarDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.designsystem.BoardTile
import app.taskeni.android.designsystem.CompletionCheck
import app.taskeni.android.designsystem.DueBadge
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.PriorityFlag
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.readable
import app.taskeni.android.designsystem.tone
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import app.taskeni.android.domain.DueStatus
import app.taskeni.android.feature.home.ItemMotion
import app.taskeni.android.feature.home.Tooltipped
import app.taskeni.android.feature.home.command
import app.taskeni.android.feature.home.handCursor
import app.taskeni.android.feature.home.listBottom
import app.taskeni.android.feature.home.motionItem
import app.taskeni.android.feature.home.pressed
import app.taskeni.android.feature.home.rememberItemMotion
import app.taskeni.android.feature.home.scaffoldSides
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.Navigator
import app.taskeni.android.shell.NewTaskFab
import app.taskeni.android.shell.RootTopBar
import app.taskeni.android.shell.Tab
import app.taskeni.android.shell.isWide
import kotlinx.coroutines.launch

/** The Search tab. */
@Composable
fun SearchScreen() {
    val vm: SearchViewModel = hiltViewModel()
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    val scope = rememberCoroutineScope()
    val config = LocalConfiguration.current
    val hardwareKeyboard = config.keyboard == Configuration.KEYBOARD_QWERTY && config.hardKeyboardHidden == Configuration.HARDKEYBOARDHIDDEN_NO
    SearchContent(
        state = state,
        actions = vm,
        onOpen = { target ->
            if (!state.showsStart) vm.rememberQuery()
            nav.open(target)
        },
        onSubmit = { scope.launch { vm.submit()?.let { nav.open(it) } } },
        // Only with a hardware keyboard: on a touch tablet the on-screen keyboard would cover half the page.
        autoFocus = hardwareKeyboard,
    )
}

private fun Navigator.open(target: SearchTarget) {
    when (target) {
        is SearchTarget.Task -> openTask(target.id)
        is SearchTarget.Place -> when (target.place.kind) {
            PlaceKind.Board -> openBoard(target.place.id.removePrefix("board."), target.place.title)
            PlaceKind.Home -> select(Tab.Home)
            PlaceKind.MyTasks -> select(Tab.MyTasks)
            PlaceKind.Inbox -> select(Tab.Inbox)
            PlaceKind.Boards -> select(Tab.Boards)
            PlaceKind.Settings -> openSettings()
            PlaceKind.NewTask -> quickAdd()
        }
    }
}

/**
 * Search: a search bar under the title, then either the start page (Recent searches, Boards) or
 * the results (places and boards the query names, then tasks with the match highlighted). Enter
 * opens the first result, Escape clears, Down moves into the results.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun SearchContent(
    state: SearchUiState,
    actions: SearchActions,
    onOpen: (SearchTarget) -> Unit,
    onSubmit: () -> Unit,
    autoFocus: Boolean,
    modifier: Modifier = Modifier,
) {
    val colors = TaskeniTheme.colors
    val scroll = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    val focus = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val motion = rememberItemMotion()

    // Ctrl+K / Ctrl+F from anywhere in the app (the shell switches to Search and asks for focus).
    val focusRequests = app.taskeni.android.shell.LocalSearchFocusRequests.current
    LaunchedEffect(focusRequests) {
        focusRequests.collect { runCatching { focus.requestFocus() } }
    }

    // Back clears the search first on single-pane windows (on wide windows back belongs to the task
    // beside the results; Escape and the clear button clear the search there).
    val back = rememberNavigationEventState(currentInfo = NavigationEventInfo.None)
    NavigationBackHandler(state = back, isBackEnabled = state.query.isNotEmpty() && !isWide(), onBackCompleted = { actions.setQuery("") })

    Scaffold(
        modifier = modifier
            .nestedScroll(scroll.nestedScrollConnection)
            .onPreviewKeyEvent { e ->
                // Ctrl/⌘+F from anywhere on the page goes back to the search field.
                if (e.pressed && e.command && e.key == Key.F) {
                    runCatching { focus.requestFocus() }
                    true
                } else false
            },
        containerColor = colors.page,
        // The keyboard is part of the bottom inset, so results scroll clear of it.
        contentWindowInsets = ScaffoldDefaults.contentWindowInsets.union(WindowInsets.ime),
        topBar = {
            Column(Modifier.background(colors.page)) {
                RootTopBar(title = "Search", scrollBehavior = scroll)
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
                    SearchField(
                        query = state.query,
                        onChange = actions::setQuery,
                        onSubmit = onSubmit,
                        onEscape = { if (state.query.isNotEmpty()) actions.setQuery("") else focusManager.clearFocus() },
                        onDown = { focusManager.moveFocus(FocusDirection.Down) },
                        modifier = Modifier.readable().fillMaxWidth().padding(horizontal = Metrics.gutter).padding(bottom = 8.dp),
                        focus = focus,
                        autoFocus = autoFocus,
                    )
                }
            }
        },
        floatingActionButton = { NewTaskFab() },
    ) { padding ->
        // One highlight style for every result row (not one per row per recomposition).
        val mark = remember(colors.highlightFill, colors.ink) { SpanStyle(background = colors.highlightFill, color = colors.ink, fontWeight = FontWeight.SemiBold) }
        LazyColumn(
            Modifier.fillMaxSize().scaffoldSides(padding),
            state = rememberLazyListState(),
            contentPadding = PaddingValues(top = 4.dp, bottom = listBottom(padding)),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (state.showsStart) start(state, actions, onOpen) else results(state, actions, onOpen, mark, motion)
        }
    }
}

/** The M3 search bar's field: "Tasks, keys and comments". */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SearchField(
    query: String,
    onChange: (String) -> Unit,
    onSubmit: () -> Unit,
    onEscape: () -> Unit,
    onDown: () -> Unit,
    focus: FocusRequester,
    autoFocus: Boolean,
    modifier: Modifier = Modifier,
) {
    val colors = TaskeniTheme.colors
    // On wide windows and with a keyboard the field takes focus when the tab opens (iOS on iPad).
    LaunchedEffect(autoFocus) {
        if (autoFocus) {
            withFrameNanos { }
            runCatching { focus.requestFocus() }
        }
    }
    Surface(shape = SearchBarDefaults.inputFieldShape, color = colors.surface, modifier = modifier) {
        SearchBarDefaults.InputField(
            query = query,
            onQueryChange = onChange,
            onSearch = { onSubmit() },
            expanded = false,
            onExpandedChange = {},
            modifier = Modifier.fillMaxWidth().focusRequester(focus).onPreviewKeyEvent { e ->
                if (!e.pressed) return@onPreviewKeyEvent false
                when (e.key) {
                    Key.Enter, Key.NumPadEnter -> { onSubmit(); true }
                    Key.Escape -> { onEscape(); true }
                    Key.DirectionDown -> { onDown(); true }
                    else -> false
                }
            },
            placeholder = { Text("Tasks, keys and comments", color = colors.placeholder) },
            leadingIcon = { LucideIcon("search", null, tint = colors.secondary, size = 22.dp) },
            trailingIcon = if (query.isNotEmpty()) ({
                Tooltipped("Clear search (Esc)") {
                    IconButton(onClick = { onChange("") }, modifier = Modifier.handCursor()) { LucideIcon("x", "Clear search", tint = colors.secondary, size = 20.dp) }
                }
            }) else null,
        )
    }
}

// ---- Start page ----

private fun LazyListScope.start(state: SearchUiState, actions: SearchActions, onOpen: (SearchTarget) -> Unit) {
    if (state.recent.isEmpty() && state.boards.isEmpty()) {
        item(key = "welcome", contentType = "empty") {
            EmptyState("search", "Search your work", "Find tasks by name, key or comment.", Modifier.readable())
        }
        return
    }
    if (state.recent.isNotEmpty()) {
        item(key = "recent-h", contentType = "header") {
            Header("Recent searches") {
                TextButton(onClick = actions::clearRecent, modifier = Modifier.semantics { contentDescription = "Clear recent searches" }) { Text("Clear") }
            }
        }
        item(key = "recent", contentType = "group") {
            Group {
                state.recent.forEachIndexed { i, q ->
                    if (i > 0) Divider()
                    RecentRow(q, onClick = { actions.setQuery(q) }, onRemove = { actions.forget(q) })
                }
            }
        }
    }
    if (state.boards.isNotEmpty()) {
        item(key = "boards-h", contentType = "header") { Header("Boards") }
        item(key = "boards", contentType = "group") {
            Group {
                state.boards.forEachIndexed { i, b ->
                    if (i > 0) Divider()
                    PlaceRow(b, onClick = { onOpen(SearchTarget.Place(b)) })
                }
            }
        }
    }
}

// ---- Results ----

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
private fun LazyListScope.results(state: SearchUiState, actions: SearchActions, onOpen: (SearchTarget) -> Unit, mark: SpanStyle, motion: ItemMotion) {
    if (state.places.isNotEmpty()) {
        item(key = "places-h", contentType = "header") { Header("Go to") }
        item(key = "places", contentType = "group") {
            Group {
                state.places.forEachIndexed { i, p ->
                    if (i > 0) Divider()
                    PlaceRow(p, onClick = { onOpen(SearchTarget.Place(p)) })
                }
            }
        }
    }
    when (val phase = state.phase) {
        is SearchPhase.Failed -> item(key = "failed", contentType = "empty") {
            EmptyState("triangle-alert", "Search didn't work", phase.message, Modifier.readable()) {
                OutlinedButton(onClick = actions::retry) { Text("Try again") }
            }
        }
        is SearchPhase.Done -> if (phase.query == state.trimmed && state.results.isNotEmpty()) {
            item(key = "tasks-h", contentType = "header") { Header(if (state.results.size == 1) "1 task" else "${state.results.size} tasks") }
            items(state.results, key = { "t-" + it.id }, contentType = { "task" }) { r ->
                ResultRow(
                    r,
                    mark = mark,
                    onClick = { onOpen(SearchTarget.Task(r.id)) },
                    onToggleDone = { actions.setDone(r, it) },
                    modifier = motionItem(motion).readable().fillMaxWidth().padding(horizontal = Metrics.gutter, vertical = 3.dp),
                )
            }
        } else if (phase.query == state.trimmed) {
            item(key = "none", contentType = "empty") {
                EmptyState(
                    "search", "No results for “${phase.query}”", "Check the spelling, or try a task key such as TSK-12.", Modifier.readable(),
                )
            }
        } else loading()
        else -> loading()
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
private fun LazyListScope.loading() {
    item(key = "loading", contentType = "loading") {
        Box(Modifier.fillMaxWidth().padding(32.dp), contentAlignment = Alignment.Center) {
            LoadingIndicator(Modifier.semantics { contentDescription = "Searching" })
        }
    }
}

// ---- Parts ----

@Composable
private fun Header(title: String, trailing: (@Composable () -> Unit)? = null) {
    Row(
        Modifier.readable().fillMaxWidth().heightIn(min = 44.dp).padding(start = Metrics.gutter + 4.dp, end = 8.dp, top = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = MaterialTheme.typography.titleSmall, color = TaskeniTheme.colors.secondary, modifier = Modifier.weight(1f).semantics { heading() })
        trailing?.invoke()
    }
}

@Composable
private fun Group(content: @Composable () -> Unit) {
    Surface(
        color = TaskeniTheme.colors.surface,
        shape = RoundedCornerShape(Metrics.cardRadius),
        modifier = Modifier.readable().fillMaxWidth().padding(horizontal = Metrics.gutter),
    ) {
        Column { content() }
    }
}

@Composable
private fun Divider() = HorizontalDivider(Modifier.padding(start = 60.dp), color = TaskeniTheme.colors.separator)

@Composable
private fun RecentRow(query: String, onClick: () -> Unit, onRemove: () -> Unit) {
    val colors = TaskeniTheme.colors
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .handCursor()
            .clickable(onClickLabel = "Search again", onClick = onClick)
            .semantics { customActions = listOf(CustomAccessibilityAction("Remove from recent searches") { onRemove(); true }) }
            .padding(start = Metrics.gutter),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(32.dp), contentAlignment = Alignment.Center) { LucideIcon("history", null, tint = colors.secondary, size = 20.dp) }
        Spacer(Modifier.width(12.dp))
        Text(query, style = MaterialTheme.typography.bodyLarge, color = colors.ink, modifier = Modifier.weight(1f), maxLines = 2, overflow = TextOverflow.Ellipsis)
        Tooltipped("Remove from recent searches") {
            IconButton(onClick = onRemove, modifier = Modifier.handCursor()) { LucideIcon("x", "Remove $query", tint = colors.tertiary, size = 18.dp) }
        }
    }
}

@Composable
private fun PlaceRow(place: SearchPlace, onClick: () -> Unit) {
    val colors = TaskeniTheme.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).handCursor().clickable(onClick = onClick).semantics(mergeDescendants = true) {}.padding(horizontal = Metrics.gutter, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (place.kind == PlaceKind.Board) {
            BoardTile(place.boardIcon, place.colorHex, place.id.removePrefix("board."), size = 32.dp)
        } else {
            Box(Modifier.size(32.dp).clip(CircleShape).background(colors.raised), contentAlignment = Alignment.Center) {
                LucideIcon(place.icon, null, tint = colors.ink, size = 18.dp)
            }
        }
        Spacer(Modifier.width(12.dp))
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
            Text(place.title, style = MaterialTheme.typography.bodyLarge, color = colors.ink, modifier = Modifier.weight(1f, fill = false), maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (place.private) {
                Spacer(Modifier.width(6.dp))
                LucideIcon("lock", "Private", tint = colors.secondary, size = 14.dp)
            }
        }
        if (place.kind != PlaceKind.Board) {
            Spacer(Modifier.width(8.dp))
            LucideIcon("arrow-up-right", null, tint = colors.tertiary, size = 18.dp)
        }
    }
}

/** A found task: completion check, the title with the query highlighted, its place, and the matching snippet. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ResultRow(r: SearchResult, mark: SpanStyle, onClick: () -> Unit, onToggleDone: (Boolean) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    var menu by rememberSaveable(r.id) { mutableStateOf(false) }
    val title = remember(r.title, r.titleHits, mark) { highlighted(r.title, r.titleHits, mark) }
    val snippet = remember(r.snippet, r.snippetHits, mark) { r.snippet?.let { highlighted(it, r.snippetHits, mark) } }
    Surface(color = colors.surface, shape = RoundedCornerShape(Metrics.rowRadius), modifier = modifier) {
        Row(
            Modifier
                .fillMaxWidth()
                .pointerInput(Unit) {
                    // Right-click opens the row's menu (desktop windows, Chromebooks, mice).
                    awaitPointerEventScope {
                        while (true) {
                            val e = awaitPointerEvent()
                            if (e.type == PointerEventType.Press && e.buttons.isSecondaryPressed) menu = true
                        }
                    }
                }
                .handCursor()
                .combinedClickable(onClick = onClick, onLongClick = { menu = true }, onLongClickLabel = "Actions")
                .semantics {
                    customActions = listOf(CustomAccessibilityAction(if (r.done) "Mark not done" else "Mark done") { onToggleDone(!r.done); true })
                }
                .padding(end = Metrics.gutter, top = 2.dp, bottom = 10.dp),
            verticalAlignment = Alignment.Top,
        ) {
            CompletionCheck(r.done, onToggleDone, priority = r.priority, taskTitle = r.title)
            Column(Modifier.weight(1f).padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    title,
                    style = TaskeniTheme.type.taskName,
                    color = if (r.done) colors.tertiary else colors.ink,
                    textDecoration = if (r.done) TextDecoration.LineThrough else null,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                )
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp), itemVerticalAlignment = Alignment.CenterVertically) {
                    if (r.due.kind != DueStatus.Kind.NONE) DueBadge(r.due.text, r.due.kind.tone(), Modifier.semantics { contentDescription = r.due.spoken })
                    PriorityFlag(r.priority)
                    Text(r.detail, style = MaterialTheme.typography.labelMedium, color = colors.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                if (snippet != null) {
                    Row(Modifier.padding(top = 2.dp), verticalAlignment = Alignment.Top) {
                        LucideIcon(r.snippetIcon, r.snippetLabel, Modifier.padding(top = 2.dp), tint = colors.tertiary, size = 14.dp)
                        Spacer(Modifier.width(6.dp))
                        Text(snippet, style = MaterialTheme.typography.bodyMedium, color = colors.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                DropdownMenuItem(
                    text = { Text("Open") },
                    leadingIcon = { LucideIcon("arrow-up-right", null, tint = colors.secondary, size = 20.dp) },
                    onClick = { menu = false; onClick() },
                )
                DropdownMenuItem(
                    text = { Text(if (r.done) "Mark not done" else "Mark done") },
                    leadingIcon = { LucideIcon("circle-check", null, tint = colors.secondary, size = 20.dp) },
                    onClick = { menu = false; onToggleDone(!r.done) },
                )
            }
        }
    }
}

private fun highlighted(text: String, hits: List<IntRange>, style: SpanStyle): AnnotatedString = buildAnnotatedString {
    append(text)
    hits.forEach { r -> if (r.first >= 0 && r.last < text.length) addStyle(style, r.first, r.last + 1) }
}
