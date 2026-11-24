package app.taskeni.android.feature.home

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.staggeredgrid.LazyStaggeredGridItemScope
import androidx.compose.foundation.lazy.staggeredgrid.LazyVerticalStaggeredGrid
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridCells
import androidx.compose.foundation.lazy.staggeredgrid.rememberLazyStaggeredGridState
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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.NewTaskFab
import app.taskeni.android.shell.RootTopBar
import app.taskeni.android.shell.Tab
import app.taskeni.android.shell.isWide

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

/**
 * Home's columns: as many cards side by side as fit at [CardMin] each (one on phones and unfolded
 * foldables, two on tablets, three in desktop windows); [CardMinLargeText] at about 150% text and up.
 */
private val CardMin = 360.dp
private val CardMinLargeText = 480.dp

/** Home's content never gets wider than three comfortable columns. */
private val HomeMaxWidth = 1480.dp

@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun HomeContent(state: HomeUiState, actions: HomeActions, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val scroll = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    val refreshState = rememberPullToRefreshState()
    // The task whose priority is being picked: its id survives rotation, folding and window resizes.
    var priorityId by rememberSaveable { mutableStateOf<String?>(null) }
    val priorityFor = remember(priorityId, state.yourTasks, state.taskSet) { priorityId?.let { state.findTask(it) } }
    val ask = remember { { t: WorkTask -> priorityId = t.id } }
    val large = largeText()
    val columns = remember(large) { StaggeredGridCells.Adaptive(if (large) CardMinLargeText else CardMin) }

    Scaffold(
        modifier = modifier
            .nestedScroll(scroll.nestedScrollConnection)
            .refreshShortcut(actions.refresh),
        topBar = { RootTopBar("Home", scroll, subtitle = state.subtitle) },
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
            if (state.error != null && !state.loaded) {
                Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), contentAlignment = Alignment.TopCenter) {
                    EmptyState("cloud-off", "Couldn't load your work", state.error) {
                        Button(onClick = actions.retry) { Text("Try again") }
                    }
                }
            } else {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                    HomeGrid(state, actions, columns, bottom = listBottom(padding), onAskPriority = ask)
                }
            }
        }
    }

    state.taskSet?.let { set ->
        HomeTaskSetSheet(set, state.today, actions.tasks, onAskPriority = ask, onDismiss = { actions.openSet(null) })
    }
    priorityFor?.let { t ->
        PriorityDialog(t, onPick = { p -> actions.tasks.setPriority(t, p); priorityId = null }, onDismiss = { priorityId = null })
    }
}

/** A task shown on Home (Your tasks or the open task set) by id. */
private fun HomeUiState.findTask(id: String): WorkTask? =
    yourTasks.values.firstNotNullOfOrNull { list -> list.firstOrNull { it.id == id } } ?: taskSet?.tasks?.firstOrNull { it.id == id }

@Composable
private fun HomeGrid(state: HomeUiState, actions: HomeActions, columns: StaggeredGridCells, bottom: Dp, onAskPriority: (WorkTask) -> Unit) {
    val gutter = if (isWide()) 24.dp else 16.dp
    val motion = rememberItemMotion()
    LazyVerticalStaggeredGrid(
        columns = columns,
        state = rememberLazyStaggeredGridState(),
        modifier = Modifier.widthIn(max = HomeMaxWidth).fillMaxSize(),
        contentPadding = PaddingValues(start = gutter, end = gutter, top = 8.dp, bottom = bottom),
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        verticalItemSpacing = 16.dp,
    ) {
        val glance = state.glance
        if (!state.loaded || glance == null) {
            items(4, key = { "loading$it" }, contentType = { "loading" }) { LoadingCard() }
            return@LazyVerticalStaggeredGrid
        }
        item(key = "glance", contentType = "glance") { GlanceCard(glance, actions.openMyTasks, actions.openSet, cardMotion(motion)) }
        item(key = "tasks", contentType = "tasks") {
            YourTasksCard(state.yourTasks, state.today, actions.tasks, onAskPriority, onSeeAll = actions.openMyTasks, modifier = cardMotion(motion))
        }
        item(key = "inbox", contentType = "inbox") { InboxCard(state.inbox, actions.openInboxGroup, actions.openInbox, cardMotion(motion)) }
        val mine = state.mine
        if (mine == null) {
            items(2, key = { "mineLoading$it" }, contentType = { "loading" }) { LoadingCard(cardMotion(motion)) }
        } else {
            item(key = "week", contentType = "week") { WeekCard(mine, actions.openSet, cardMotion(motion)) }
            item(key = "waiting", contentType = "waiting") { WaitingCard(mine, actions.openTask, cardMotion(motion)) }
            item(key = "done", contentType = "done") { DoneCard(mine.done, actions.openTask, actions.openSet, cardMotion(motion)) }
            item(key = "time", contentType = "time") { TimeCard(mine.time, actions.openBoard, cardMotion(motion)) }
            item(key = "boards", contentType = "boards") { BoardsCard(mine.boards, actions.openBoard, cardMotion(motion)) }
            item(key = "following", contentType = "following") { FollowingCard(mine.following, actions.openTask, cardMotion(motion)) }
        }
        item(key = "workspace", contentType = "workspace") { WorkspaceCard(cardMotion(motion)) }
    }
}

/** Cards fade in and slide to their new place (Material 3 Expressive motion) as the data arrives. */
private fun LazyStaggeredGridItemScope.cardMotion(motion: ItemMotion): Modifier =
    Modifier.animateItem(fadeInSpec = motion.fade, placementSpec = motion.place, fadeOutSpec = motion.fade)
