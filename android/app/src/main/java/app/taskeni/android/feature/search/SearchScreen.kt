package app.taskeni.android.feature.search

import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconButton
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SearchBarDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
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
import app.taskeni.android.domain.DueStatus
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
        autoFocus = isWide() || hardwareKeyboard,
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

    Scaffold(
        modifier = modifier.nestedScroll(scroll.nestedScrollConnection),
        containerColor = colors.page,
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
        LazyColumn(
            Modifier.padding(padding).fillMaxSize(),
            contentPadding = PaddingValues(top = 4.dp, bottom = 112.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (state.showsStart) start(state, actions, onOpen) else results(state, actions, onOpen)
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
                if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                when (e.key) {
                    Key.Enter, Key.NumPadEnter -> { onSubmit(); true }
                    Key.Escape -> { onEscape(); true }
                    Key.DirectionDown -> { onDown(); true }
                    else -> false
                }
            },
            placeholder = { Text("Tasks, keys and comments", color = colors.placeholder) },
            leadingIcon = { LucideIcon("search", null, tint = colors.secondary, size = 22.dp) },
            trailingIcon = if (query.isNotEmpty()) ({ IconButton(onClick = { onChange("") }) { LucideIcon("x", "Clear search", tint = colors.secondary, size = 20.dp) } }) else null,
        )
    }
}

// ---- Start page ----

private fun LazyListScope.start(state: SearchUiState, actions: SearchActions, onOpen: (SearchTarget) -> Unit) {
    if (state.recent.isEmpty() && state.boards.isEmpty()) {
        item(key = "welcome") {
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
private fun LazyListScope.results(state: SearchUiState, actions: SearchActions, onOpen: (SearchTarget) -> Unit) {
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
        is SearchPhase.Failed -> item(key = "failed") {
            EmptyState("triangle-alert", "Search didn't work", phase.message, Modifier.readable()) {
                OutlinedButton(onClick = actions::retry) { Text("Try again") }
            }
        }
        is SearchPhase.Done -> if (phase.query == state.trimmed && state.results.isNotEmpty()) {
            item(key = "tasks-h", contentType = "header") { Header(if (state.results.size == 1) "1 task" else "${state.results.size} tasks") }
            items(state.results, key = { "t-" + it.id }, contentType = { "task" }) { r ->
                ResultRow(
                    r,
                    onClick = { onOpen(SearchTarget.Task(r.id)) },
                    onToggleDone = { actions.setDone(r, it) },
                    modifier = Modifier.readable().fillMaxWidth().padding(horizontal = 12.dp, vertical = 3.dp).animateItem(),
                )
            }
        } else if (phase.query == state.trimmed) {
            item(key = "none") {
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
    item(key = "loading") {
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
        modifier = Modifier.readable().fillMaxWidth().padding(horizontal = 12.dp),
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
            .clickable(onClickLabel = "Search again", onClick = onClick)
            .semantics { customActions = listOf(CustomAccessibilityAction("Remove from recent searches") { onRemove(); true }) }
            .padding(start = Metrics.gutter),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(32.dp), contentAlignment = Alignment.Center) { LucideIcon("history", null, tint = colors.secondary, size = 20.dp) }
        Spacer(Modifier.width(12.dp))
        Text(query, style = MaterialTheme.typography.bodyLarge, color = colors.ink, modifier = Modifier.weight(1f), maxLines = 2, overflow = TextOverflow.Ellipsis)
        IconButton(onClick = onRemove) { LucideIcon("x", "Remove $query", tint = colors.tertiary, size = 18.dp) }
    }
}

@Composable
private fun PlaceRow(place: SearchPlace, onClick: () -> Unit) {
    val colors = TaskeniTheme.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(onClick = onClick).semantics(mergeDescendants = true) {}.padding(horizontal = Metrics.gutter, vertical = 8.dp),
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
@Composable
private fun ResultRow(r: SearchResult, onClick: () -> Unit, onToggleDone: (Boolean) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val mark = SpanStyle(background = colors.highlightFill, color = colors.ink, fontWeight = FontWeight.SemiBold)
    val title = remember(r.title, r.titleHits, mark) { highlighted(r.title, r.titleHits, mark) }
    val snippet = remember(r.snippet, r.snippetHits, mark) { r.snippet?.let { highlighted(it, r.snippetHits, mark) } }
    Surface(color = colors.surface, shape = RoundedCornerShape(Metrics.rowRadius), modifier = modifier) {
        Row(
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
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
        }
    }
}

private fun highlighted(text: String, hits: List<IntRange>, style: SpanStyle): AnnotatedString = buildAnnotatedString {
    append(text)
    hits.forEach { r -> if (r.first >= 0 && r.last < text.length) addStyle(style, r.first, r.last + 1) }
}
