package app.taskeni.android.feature.mytasks

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.pulltorefresh.PullToRefreshDefaults
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.PriorityOrder
import app.taskeni.android.designsystem.TaskRow
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.priority
import app.taskeni.android.designsystem.readable
import app.taskeni.android.domain.DueText
import app.taskeni.android.feature.home.ItemMotion
import app.taskeni.android.feature.home.PriorityDialog
import app.taskeni.android.feature.home.handCursor
import app.taskeni.android.feature.home.listBottom
import app.taskeni.android.feature.home.motionItem
import app.taskeni.android.feature.home.refreshShortcut
import app.taskeni.android.feature.home.rememberItemMotion
import app.taskeni.android.feature.home.scaffoldSides
import app.taskeni.android.feature.home.TaskCommands
import app.taskeni.android.feature.home.WorkTask
import app.taskeni.android.feature.home.rememberCopyLink
import app.taskeni.android.feature.home.taskMenu
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.NewTaskFab
import app.taskeni.android.shell.RootTopBar

/** What My tasks' content asks for. */
@Stable
class MyTasksActions(
    val refresh: () -> Unit = {},
    val retry: () -> Unit = {},
    val setFilter: (MyTasksFilter) -> Unit = {},
    val clearFilters: () -> Unit = {},
    val tasks: TaskCommands = TaskCommands(),
)

/** My tasks (tab root): every open task assigned to you, by when it's due. */
@Composable
fun MyTasksScreen() {
    val vm: MyTasksViewModel = hiltViewModel()
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    val copy = rememberCopyLink { vm.linkCopied() }
    val actions = remember(vm, nav, copy) {
        MyTasksActions(
            refresh = vm::refresh,
            retry = vm::retry,
            setFilter = vm::setFilter,
            clearFilters = vm::clearFilters,
            tasks = TaskCommands(
                open = { nav.openTask(it.ref) },
                setDone = vm::setDone,
                reschedule = vm::reschedule,
                setPriority = vm::setPriority,
                openBoard = { nav.openBoard(it.boardId, it.board) },
                copyLink = { copy(vm.link(it)) },
            ),
        )
    }
    MyTasksContent(state, actions)
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun MyTasksContent(state: MyTasksUiState, actions: MyTasksActions, modifier: Modifier = Modifier, completedExpanded: Boolean = false) {
    val colors = TaskeniTheme.colors
    val scroll = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    val refreshState = rememberPullToRefreshState()
    // The task whose priority is being picked, by id so the dialog survives rotation and resizing.
    var priorityId by rememberSaveable { mutableStateOf<String?>(null) }
    val priorityFor = remember(priorityId, state.groups, state.completed) { priorityId?.let { state.findTask(it) } }
    var showCompleted by rememberSaveable { mutableStateOf(completedExpanded) }
    val ask = remember { { t: WorkTask -> priorityId = t.id } }
    val motion = rememberItemMotion()

    Scaffold(
        modifier = modifier
            .nestedScroll(scroll.nestedScrollConnection)
            .refreshShortcut(actions.refresh),
        topBar = { RootTopBar("My tasks", scroll, subtitle = state.counts) },
        floatingActionButton = { NewTaskFab() },
        containerColor = colors.page,
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = state.refreshing,
            onRefresh = actions.refresh,
            state = refreshState,
            modifier = Modifier.fillMaxSize().scaffoldSides(padding),
            indicator = {
                PullToRefreshDefaults.LoadingIndicator(state = refreshState, isRefreshing = state.refreshing, modifier = Modifier.align(Alignment.TopCenter))
            },
        ) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                LazyColumn(
                    Modifier.readable().fillMaxSize(),
                    state = rememberLazyListState(),
                    contentPadding = PaddingValues(start = Metrics.gutter, end = Metrics.gutter, top = 4.dp, bottom = listBottom(padding)),
                ) {
                    when {
                        !state.loaded && state.error != null -> item(key = "error") {
                            EmptyState("cloud-off", "Couldn't load your work", state.error) {
                                Button(onClick = actions.retry) { Text("Try again") }
                            }
                        }
                        !state.loaded -> skeleton()
                        else -> {
                            item(key = "filters", contentType = "filters") { FilterBar(state, actions) }
                            if (state.empty) {
                                item(key = "empty", contentType = "empty") {
                                    if (state.filtered) {
                                        EmptyState("list-filter", "No tasks match", "Try another board or priority.") {
                                            OutlinedButton(onClick = actions.clearFilters) { Text("Clear filters") }
                                        }
                                    } else {
                                        EmptyState("circle-check", "Nothing assigned to you", "Tasks assigned to you show up here, overdue first.")
                                    }
                                }
                            }
                            state.groups.forEach { g ->
                                item(key = "h-${g.id}", contentType = "header") {
                                    GroupHeader(g.title, g.tasks.size, toneColor(g.tone), motionItem(motion))
                                }
                                taskItems(g.id, g.tasks, state.today, actions.tasks, ask, motion)
                            }
                            if (state.completed.isNotEmpty()) {
                                item(key = "h-completed", contentType = "completedHeader") {
                                    CompletedHeader(state.completed.size, showCompleted, { showCompleted = !showCompleted }, motionItem(motion))
                                }
                                if (showCompleted) taskItems("completed", state.completed, state.today, actions.tasks, ask, motion)
                            }
                        }
                    }
                }
            }
        }
    }
    priorityFor?.let { t ->
        PriorityDialog(t, onPick = { p -> actions.tasks.setPriority(t, p); priorityId = null }, onDismiss = { priorityId = null })
    }
}

private fun MyTasksUiState.findTask(id: String): WorkTask? =
    groups.firstNotNullOfOrNull { g -> g.tasks.firstOrNull { it.id == id } } ?: completed.firstOrNull { it.id == id }
@Composable
private fun toneColor(tone: GroupTone): Color {
    val c = TaskeniTheme.colors
    return when (tone) {
        GroupTone.Danger -> c.danger
        GroupTone.Highlight -> c.highlight
        GroupTone.Info -> c.info
        GroupTone.Neutral -> c.tertiary
        GroupTone.Faint -> c.placeholder
    }
}

/** M3 Expressive segmented list: big outer corners, small inner ones, 2dp between rows. */
private fun rowShape(index: Int, size: Int) = RoundedCornerShape(
    topStart = if (index == 0) 20.dp else 4.dp, topEnd = if (index == 0) 20.dp else 4.dp,
    bottomStart = if (index == size - 1) 20.dp else 4.dp, bottomEnd = if (index == size - 1) 20.dp else 4.dp,
)

private fun LazyListScope.taskItems(group: String, tasks: List<WorkTask>, today: String, commands: TaskCommands, ask: (WorkTask) -> Unit, motion: ItemMotion) {
    itemsIndexed(tasks, key = { _, t -> "$group-${t.id}" }, contentType = { _, _ -> "task" }) { i, t ->
        val actions = remember(t, today, commands) { taskMenu(t, today, commands, ask) }
        TaskRow(
            t.row, today,
            onClick = { commands.open(t) },
            onToggleDone = { commands.setDone(t, it) },
            onTomorrow = { commands.reschedule(t, DueText.add(1, today)) },
            actions = actions,
            modifier = motionItem(motion)
                .padding(top = if (i == 0) 0.dp else 2.dp)
                .clip(rowShape(i, tasks.size))
                .handCursor(),
        )
    }
}

private fun LazyListScope.skeleton() {
    items(6, key = { "skeleton$it" }, contentType = { "skeleton" }) { i ->
        Box(
            Modifier
                .padding(top = if (i == 0) 12.dp else 2.dp)
                .clip(rowShape(i, 6))
                .semantics { contentDescription = "Loading" },
        ) { SkeletonRow(i) }
    }
}

@Composable
private fun SkeletonRow(i: Int) {
    val colors = TaskeniTheme.colors
    Row(Modifier.fillMaxWidth().background(colors.surface).padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(22.dp).clip(CircleShape).background(colors.raised))
        Spacer(Modifier.width(14.dp))
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.fillMaxWidth(if (i % 2 == 0) 0.7f else 0.5f).height(14.dp).clip(RoundedCornerShape(7.dp)).background(colors.raised))
            Box(Modifier.fillMaxWidth(0.3f).height(10.dp).clip(RoundedCornerShape(5.dp)).background(colors.raised))
        }
    }
}

@Composable
private fun GroupHeader(title: String, count: Int, dot: Color, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    Row(
        modifier
            .fillMaxWidth()
            .padding(top = 20.dp, bottom = 8.dp, start = 4.dp)
            .semantics(mergeDescendants = true) { heading() },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(dot))
        Spacer(Modifier.width(8.dp))
        Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = colors.ink)
        Spacer(Modifier.width(8.dp))
        Text("$count", style = MaterialTheme.typography.titleSmall.copy(fontFeatureSettings = "tnum"), color = colors.secondary)
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun CompletedHeader(count: Int, expanded: Boolean, onToggle: () -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val turn = animateFloatAsState(if (expanded) 180f else 0f, MaterialTheme.motionScheme.fastSpatialSpec(), label = "chevron")
    Row(
        modifier
            .fillMaxWidth()
            .padding(top = 20.dp, bottom = 8.dp)
            .clip(RoundedCornerShape(12.dp))
            .handCursor()
            .clickable(onClickLabel = if (expanded) "Hide" else "Show", role = Role.Button, onClick = onToggle)
            .heightIn(min = Metrics.touch)
            .padding(start = 4.dp, end = 8.dp)
            .semantics(mergeDescendants = true) {
                heading()
                stateDescription = if (expanded) "Expanded" else "Collapsed"
            },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(colors.success))
        Spacer(Modifier.width(8.dp))
        Text("Completed today", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = colors.ink)
        Spacer(Modifier.width(8.dp))
        Text("$count", style = MaterialTheme.typography.titleSmall.copy(fontFeatureSettings = "tnum"), color = colors.secondary, modifier = Modifier.weight(1f))
        LucideIcon("chevron-down", null, tint = colors.secondary, size = 20.dp, modifier = Modifier.graphicsLayer { rotationZ = turn.value })
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FilterBar(state: MyTasksUiState, actions: MyTasksActions) {
    val colors = TaskeniTheme.colors
    val f = state.filter
    val boardOptions = remember(state.boards) { listOf("" to "All boards") + state.boards.map { it.id to it.name } }
    val priorityOptions = remember(colors) { listOf("" to "Any priority") + PriorityOrder.filter { it != "none" }.map { it to colors.priority(it).label } }
    Column(Modifier.fillMaxWidth().padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (state.groups.isNotEmpty()) {
            Text(state.boardsLine, style = MaterialTheme.typography.bodyMedium, color = colors.secondary, modifier = Modifier.padding(start = 4.dp))
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val boardName = state.boards.firstOrNull { it.id == f.board }?.name
            MenuChip(
                label = boardName ?: "Board",
                icon = "columns-3",
                selected = f.board.isNotEmpty(),
                description = "Board: ${boardName ?: "All boards"}",
                options = boardOptions,
                current = f.board,
                onPick = { actions.setFilter(f.copy(board = it)) },
            )
            MenuChip(
                label = if (f.priority.isEmpty()) "Priority" else colors.priority(f.priority).label,
                icon = "flag",
                selected = f.priority.isNotEmpty(),
                description = "Priority: ${if (f.priority.isEmpty()) "Any priority" else colors.priority(f.priority).label}",
                options = priorityOptions,
                current = f.priority,
                onPick = { actions.setFilter(f.copy(priority = it)) },
                optionIcon = { p -> if (p.isEmpty()) null else "flag" to colors.priority(p).dot },
            )
            MenuChip(
                label = "Sort: ${f.sort.label}",
                icon = "arrow-up-down",
                selected = false,
                description = "Sort by ${f.sort.label}",
                options = MyTasksSort.entries.map { it.wire to it.label },
                current = f.sort.wire,
                onPick = { actions.setFilter(f.copy(sort = MyTasksSort.of(it))) },
            )
            if (state.filtered) {
                AssistChip(onClick = actions.clearFilters, label = { Text("Clear filters") }, leadingIcon = { LucideIcon("x", null, size = 18.dp) })
            }
        }
    }
}

/** A filter chip that opens a menu of choices (the current one checked). */
@Composable
private fun MenuChip(
    label: String,
    icon: String,
    selected: Boolean,
    description: String,
    options: List<Pair<String, String>>,
    current: String,
    onPick: (String) -> Unit,
    optionIcon: (String) -> Pair<String, Color>? = { null },
) {
    val colors = TaskeniTheme.colors
    var open by rememberSaveable { mutableStateOf(false) }
    Box {
        FilterChip(
            selected = selected,
            onClick = { open = true },
            label = { Text(label, maxLines = 1) },
            leadingIcon = { LucideIcon(icon, null, size = 18.dp) },
            trailingIcon = { LucideIcon("chevron-down", null, size = 18.dp) },
            colors = FilterChipDefaults.filterChipColors(containerColor = colors.surface),
            modifier = Modifier.handCursor().semantics { contentDescription = description },
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            options.forEach { (value, text) ->
                DropdownMenuItem(
                    text = { Text(text) },
                    leadingIcon = optionIcon(value)?.let { (name, tint) -> { LucideIcon(name, null, tint = tint, size = 18.dp) } },
                    trailingIcon = if (value == current) ({ LucideIcon("check", "Selected", size = 18.dp) }) else null,
                    onClick = { open = false; onPick(value) },
                )
            }
        }
    }
}
