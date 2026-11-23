package app.taskeni.android.feature.home

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.staggeredgrid.LazyVerticalStaggeredGrid
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridCells
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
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
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.NewTaskFab
import app.taskeni.android.shell.RootTopBar
import app.taskeni.android.shell.Tab

/** What Home's content asks for. Tests pass no-ops; [HomeScreen] wires the view model and navigator. */
@Stable
class HomeActions(
    val refresh: () -> Unit = {},
    val retry: () -> Unit = {},
    val openTask: (String) -> Unit = {},
    val openBoard: (String, String) -> Unit = { _, _ -> },
    val openMyTasks: () -> Unit = {},
    val openInbox: () -> Unit = {},
    val openInboxGroup: (InboxGroup) -> Unit = {},
    val openSet: (TaskSetSource?) -> Unit = {},
    val tasks: TaskCommands = TaskCommands(),
)

/** Home (tab root): your work at a glance, as cards. */
@Composable
fun HomeScreen() {
    val vm: HomeViewModel = hiltViewModel()
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    val copy = rememberCopyLink { vm.linkCopied() }
    val actions = remember(vm, nav, copy) {
        HomeActions(
            refresh = vm::refresh,
            retry = vm::retry,
            openTask = { nav.openTask(it) },
            openBoard = { id, name -> nav.openBoard(id, name) },
            openMyTasks = { nav.select(Tab.MyTasks) },
            openInbox = { nav.select(Tab.Inbox) },
            openInboxGroup = { g ->
                vm.markRead(g)
                if (g.taskRef != null) nav.openTask(g.taskRef) else nav.select(Tab.Inbox)
            },
            openSet = vm::openSet,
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
    HomeContent(state, actions)
}

/** Two columns when the pane is wide enough for two readable cards, else one. */
private class HomeColumns(private val fontScale: Float) : StaggeredGridCells {
    override fun Density.calculateCrossAxisCellSizes(availableSize: Int, spacing: Int): IntArray {
        val twoAt = (if (fontScale >= 1.5f) 960.dp else 700.dp).roundToPx()
        val n = if (availableSize >= twoAt) 2 else 1
        val cell = (availableSize - spacing * (n - 1)) / n
        return IntArray(n) { cell }
    }

    override fun equals(other: Any?) = other is HomeColumns && other.fontScale == fontScale
    override fun hashCode() = fontScale.hashCode()
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun HomeContent(state: HomeUiState, actions: HomeActions, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val scroll = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    val refreshState = rememberPullToRefreshState()
    var priorityFor by remember { mutableStateOf<WorkTask?>(null) }
    val fontScale = LocalDensity.current.fontScale
    val columns = remember(fontScale) { HomeColumns(fontScale) }

    Scaffold(
        modifier = modifier
            .nestedScroll(scroll.nestedScrollConnection)
            .onPreviewKeyEvent { e ->
                if (e.type == KeyEventType.KeyDown && e.isCtrlPressed && e.key == Key.R) { actions.refresh(); true } else false
            },
        topBar = { RootTopBar("Home", scroll, subtitle = state.subtitle) },
        floatingActionButton = { NewTaskFab() },
        containerColor = colors.page,
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = state.refreshing,
            onRefresh = actions.refresh,
            state = refreshState,
            modifier = Modifier.padding(padding).fillMaxSize(),
            indicator = {
                PullToRefreshDefaults.LoadingIndicator(state = refreshState, isRefreshing = state.refreshing, modifier = Modifier.align(Alignment.TopCenter))
            },
        ) {
            if (state.error != null && !state.loaded) {
                Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), contentAlignment = Alignment.TopCenter) {
                    EmptyState("cloud-off", "Couldn't load your work", state.error) {
                        Button(onClick = actions.retry) { Text("Try again") }
                    }
                }
            } else {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                    HomeGrid(state, actions, columns, onAskPriority = { priorityFor = it })
                }
            }
        }
    }

    state.taskSet?.let { set ->
        HomeTaskSetSheet(set, state.today, actions.tasks, onAskPriority = { priorityFor = it }, onDismiss = { actions.openSet(null) })
    }
    priorityFor?.let { t ->
        PriorityDialog(t, onPick = { p -> actions.tasks.setPriority(t, p); priorityFor = null }, onDismiss = { priorityFor = null })
    }
}

@Composable
private fun HomeGrid(state: HomeUiState, actions: HomeActions, columns: StaggeredGridCells, onAskPriority: (WorkTask) -> Unit) {
    val wide = app.taskeni.android.shell.isWide()
    LazyVerticalStaggeredGrid(
        columns = columns,
        modifier = Modifier.widthIn(max = 1120.dp).fillMaxSize(),
        contentPadding = PaddingValues(start = if (wide) 24.dp else 16.dp, end = if (wide) 24.dp else 16.dp, top = 8.dp, bottom = 104.dp),
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        verticalItemSpacing = 16.dp,
    ) {
        val glance = state.glance
        if (!state.loaded || glance == null) {
            items(4, key = { "loading$it" }, contentType = { "loading" }) { LoadingCard() }
            return@LazyVerticalStaggeredGrid
        }
        item(key = "glance", contentType = "glance") { GlanceCard(glance, actions.openMyTasks, actions.openSet) }
        item(key = "tasks", contentType = "tasks") {
            YourTasksCard(state.yourTasks, state.today, actions.tasks, onAskPriority, onSeeAll = actions.openMyTasks)
        }
        item(key = "inbox", contentType = "inbox") { InboxCard(state.inbox, actions.openInboxGroup, actions.openInbox) }
        val mine = state.mine
        if (mine == null) {
            items(2, key = { "mineLoading$it" }, contentType = { "loading" }) { LoadingCard() }
        } else {
            item(key = "week", contentType = "week") { WeekCard(mine, actions.openSet) }
            item(key = "waiting", contentType = "waiting") { WaitingCard(mine, actions.openTask) }
            item(key = "done", contentType = "done") { DoneCard(mine.done, actions.openTask, actions.openSet) }
            item(key = "time", contentType = "time") { TimeCard(mine.time, actions.openBoard) }
            item(key = "boards", contentType = "boards") { BoardsCard(mine.boards, actions.openBoard) }
            item(key = "following", contentType = "following") { FollowingCard(mine.following, actions.openTask) }
        }
        item(key = "workspace", contentType = "workspace") { WorkspaceCard() }
    }
}
