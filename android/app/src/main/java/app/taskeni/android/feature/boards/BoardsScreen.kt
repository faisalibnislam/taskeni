package app.taskeni.android.feature.boards

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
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
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.designsystem.BoardTile
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.SectionHeader
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.readable
import app.taskeni.android.feature.board.TipIconButton
import app.taskeni.android.feature.board.handCursor
import app.taskeni.android.feature.board.outsideCutout
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.NewTaskFab
import app.taskeni.android.shell.RootTopBar

/** What the Boards page can ask for (defaults do nothing, for tests and previews). */
@Stable
interface BoardsActions {
    fun open(board: BoardItem) {}
    fun setStarred(board: BoardItem, starred: Boolean) {}
    fun refresh() {}
    fun setQuery(query: String) {}
}

object NoBoardsActions : BoardsActions

/** The Boards tab: starred boards, then boards by category (or A–Z). */
@Composable
fun BoardsScreen() {
    val vm = hiltViewModel<BoardsViewModel>()
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    val actions = remember(vm, nav) {
        object : BoardsActions {
            override fun open(board: BoardItem) = nav.openBoard(board.id, board.name)
            override fun setStarred(board: BoardItem, starred: Boolean) = vm.setStarred(board.id, starred)
            override fun refresh() = vm.refresh()
            override fun setQuery(query: String) = vm.setQuery(query)
        }
    }
    BoardsContent(state, actions)
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun BoardsContent(state: BoardsUiState, actions: BoardsActions, modifier: Modifier = Modifier) {
    val scroll = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    Scaffold(
        modifier = modifier.nestedScroll(scroll.nestedScrollConnection),
        containerColor = TaskeniTheme.colors.page,
        topBar = { RootTopBar("Boards", scroll) },
        floatingActionButton = { NewTaskFab() },
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = state.refreshing,
            onRefresh = actions::refresh,
            modifier = Modifier.fillMaxSize().padding(padding).outsideCutout(),
        ) {
            when {
                !state.loaded && state.error != null -> EmptyState(
                    "cloud-off", "Couldn't load your boards", state.error, Modifier.align(Alignment.Center),
                ) { TextButton(onClick = actions::refresh) { Text("Try again") } }
                !state.loaded -> LoadingIndicator(Modifier.align(Alignment.Center).size(56.dp).semantics { contentDescription = "Loading boards" })
                state.count == 0 -> EmptyState(
                    "columns-3", "No boards yet", "Boards you create or join on Taskeni show up here.",
                    Modifier.align(Alignment.Center),
                )
                else -> BoxWithConstraints(Modifier.fillMaxSize()) {
                    // The first item on screen, so switching between the list and the grid (folding,
                    // resizing, rotating) keeps the place.
                    var anchor by rememberSaveable { mutableStateOf<String?>(null) }
                    if (maxWidth >= 600.dp) BoardsGrid(state, actions, anchor) { anchor = it } else BoardsList(state, actions, anchor) { anchor = it }
                }
            }
        }
    }
}

// ---- Phone: grouped rows ----

/** The keys of the page's items in order: the phone list, or the wide grid (no untitled headers). */
internal fun boardsKeys(sections: List<BoardSection>, grid: Boolean): List<String> = buildList {
    add("search")
    if (sections.isEmpty()) add("none")
    sections.forEach { s ->
        if (!grid || s.title != null) add("h-${s.id}")
        s.boards.forEach { add("${s.id}-${it.id}") }
    }
}

@Composable
private fun BoardsList(state: BoardsUiState, actions: BoardsActions, anchor: String?, onAnchor: (String) -> Unit) {
    val keys = remember(state.sections) { boardsKeys(state.sections, grid = false) }
    val listState = rememberLazyListState(initialFirstVisibleItemIndex = anchor?.let { keys.indexOf(it) }?.coerceAtLeast(0) ?: 0)
    LaunchedEffect(listState, keys) { snapshotFlow { listState.firstVisibleItemIndex }.collect { i -> keys.getOrNull(i)?.let(onAnchor) } }
    LazyColumn(
        Modifier.fillMaxSize(),
        state = listState,
        contentPadding = PaddingValues(bottom = 112.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        item(key = "search", contentType = "search") { SearchField(state.query, actions::setQuery, Modifier.readable().fillMaxWidth().padding(horizontal = Metrics.gutter).padding(bottom = 4.dp)) }
        if (state.sections.isEmpty()) item(key = "none", contentType = "none") { NoMatches(state.query) }
        state.sections.forEach { section ->
            item(key = "h-${section.id}", contentType = "header") {
                if (section.title != null) SectionHeader(section.title, Modifier.readable().padding(top = 8.dp))
                else Spacer(Modifier.size(8.dp))
            }
            itemsIndexed(section.boards, key = { _, b -> "${section.id}-${b.id}" }, contentType = { _, _ -> "board" }) { i, board ->
                val shape = RoundedCornerShape(
                    topStart = if (i == 0) Metrics.rowRadius else 0.dp, topEnd = if (i == 0) Metrics.rowRadius else 0.dp,
                    bottomStart = if (i == section.boards.lastIndex) Metrics.rowRadius else 0.dp, bottomEnd = if (i == section.boards.lastIndex) Metrics.rowRadius else 0.dp,
                )
                BoardEntry(board, actions, shape, compact = true, modifier = Modifier.readable().fillMaxWidth().padding(horizontal = Metrics.gutter).animateItem())
            }
        }
    }
}

// ---- Wide: a responsive grid of cards ----

@Composable
private fun BoardsGrid(state: BoardsUiState, actions: BoardsActions, anchor: String?, onAnchor: (String) -> Unit) {
    val keys = remember(state.sections) { boardsKeys(state.sections, grid = true) }
    val gridState = rememberLazyGridState(initialFirstVisibleItemIndex = anchor?.let { keys.indexOf(it) }?.coerceAtLeast(0) ?: 0)
    LaunchedEffect(gridState, keys) { snapshotFlow { gridState.firstVisibleItemIndex }.collect { i -> keys.getOrNull(i)?.let(onAnchor) } }
    LazyVerticalGrid(
        columns = GridCells.Adaptive(300.dp),
        state = gridState,
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 24.dp, end = 24.dp, bottom = 48.dp),
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item(key = "search", span = { GridItemSpan(maxLineSpan) }, contentType = "search") {
            Box { SearchField(state.query, actions::setQuery, Modifier.readable().fillMaxWidth()) }
        }
        if (state.sections.isEmpty()) item(key = "none", span = { GridItemSpan(maxLineSpan) }, contentType = "none") { NoMatches(state.query) }
        state.sections.forEach { section ->
            if (section.title != null) {
                item(key = "h-${section.id}", span = { GridItemSpan(maxLineSpan) }, contentType = "header") {
                    Text(
                        section.title,
                        style = MaterialTheme.typography.titleSmall,
                        color = TaskeniTheme.colors.secondary,
                        modifier = Modifier.padding(start = 4.dp, top = 16.dp).semantics { heading() },
                    )
                }
            }
            items(section.boards, key = { b -> "${section.id}-${b.id}" }, contentType = { "board" }) { board ->
                BoardEntry(board, actions, RoundedCornerShape(Metrics.cardRadius), compact = false, modifier = Modifier.fillMaxWidth().animateItem())
            }
        }
    }
}

// ---- A board ----

/**
 * A board in the directory: tile, name (with a lock when private), description, counts and a star.
 * Tap opens it; long-press or right-click for Open and Star; TalkBack gets Star/Unstar as an action.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BoardEntry(board: BoardItem, actions: BoardsActions, shape: Shape, compact: Boolean, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    var menu by rememberSaveable(board.id) { mutableStateOf(false) }
    val starLabel = if (board.starred) "Unstar" else "Star"
    val a11y = remember(board.id, board.starred) {
        listOf(CustomAccessibilityAction(starLabel) { actions.setStarred(board, !board.starred); true })
    }
    Box(modifier) {
        Row(
            Modifier
                .fillMaxWidth()
                .clip(shape)
                .background(colors.surface)
                .pointerInput(board.id) {
                    awaitPointerEventScope {
                        while (true) {
                            val e = awaitPointerEvent()
                            if (e.type == PointerEventType.Press && e.buttons.isSecondaryPressed) menu = true
                        }
                    }
                }
                .handCursor()
                .combinedClickable(onClickLabel = "Open", onLongClickLabel = "More", onLongClick = { menu = true }) { actions.open(board) }
                .heightIn(min = if (compact) 72.dp else 120.dp)
                .padding(start = 16.dp, top = 12.dp, bottom = 12.dp, end = 4.dp)
                .semantics(mergeDescendants = true) { customActions = a11y },
            verticalAlignment = if (compact) Alignment.CenterVertically else Alignment.Top,
        ) {
            BoardTile(board.icon, board.colorHex, board.id, size = 44.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f).padding(top = if (compact) 0.dp else 2.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(board.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = colors.ink,
                        maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    if (board.private) {
                        Spacer(Modifier.width(6.dp))
                        LucideIcon("lock", "Private", tint = colors.secondary, size = 14.dp)
                    }
                }
                board.description?.let {
                    Text(it, style = MaterialTheme.typography.bodyMedium, color = colors.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                if (board.hasCounts) Counts(board)
            }
            StarButton(board.starred, board.name) { actions.setStarred(board, !board.starred) }
        }
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Text("Open") }, leadingIcon = { LucideIcon("arrow-up-right", null, size = 20.dp) }, onClick = { menu = false; actions.open(board) })
            DropdownMenuItem(text = { Text(starLabel) }, leadingIcon = { LucideIcon("star", null, size = 20.dp) }, onClick = { menu = false; actions.setStarred(board, !board.starred) })
        }
    }
}

@Composable
private fun Counts(board: BoardItem) {
    val colors = TaskeniTheme.colors
    val style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = "tnum")
    FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(if (board.total == 1) "1 task" else "${board.total} tasks", style = style, color = colors.secondary)
        Text("·", style = style, color = colors.tertiary)
        Text("${board.done} done", style = style, color = colors.secondary)
        if (board.overdue > 0) {
            Text("·", style = style, color = colors.tertiary)
            Text("${board.overdue} overdue", style = style, color = colors.danger)
        }
    }
}

@Composable
private fun StarButton(starred: Boolean, name: String, onToggle: () -> Unit) {
    val colors = TaskeniTheme.colors
    val pop by animateFloatAsState(if (starred) 1f else 0.9f, MaterialTheme.motionScheme.fastSpatialSpec(), label = "star")
    TipIconButton(if (starred) "Unstar" else "Star", onClick = onToggle, modifier = Modifier.semantics { stateDescription = if (starred) "Starred" else "Not starred" }) {
        LucideIcon(
            if (starred) "star-filled" else "star",
            if (starred) "Unstar $name" else "Star $name",
            Modifier.scale(pop),
            tint = if (starred) colors.warning else colors.tertiary,
            size = 22.dp,
        )
    }
}

@Composable
private fun SearchField(query: String, onQuery: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    TextField(
        value = query,
        onValueChange = onQuery,
        placeholder = { Text("Search boards") },
        singleLine = true,
        leadingIcon = { LucideIcon("search", null, tint = colors.secondary, size = 20.dp) },
        trailingIcon = if (query.isNotEmpty()) ({ TipIconButton("Clear search", onClick = { onQuery("") }) { LucideIcon("x", "Clear search", size = 20.dp) } }) else null,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        shape = RoundedCornerShape(28.dp),
        colors = TextFieldDefaults.colors(
            focusedContainerColor = colors.surface, unfocusedContainerColor = colors.surface,
            focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent,
        ),
        modifier = modifier,
    )
}

@Composable
private fun NoMatches(query: String) {
    EmptyState("search", "No results for “${query.trim()}”", "Check the spelling or try a new search.")
}
