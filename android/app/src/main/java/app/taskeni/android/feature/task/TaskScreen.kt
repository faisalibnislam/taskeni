package app.taskeni.android.feature.task

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.browser.customtabs.CustomTabsIntent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.window.core.layout.WindowSizeClass
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.feature.board.TipIconButton
import app.taskeni.android.feature.board.outsideCutout
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.TaskeniCard
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.readable
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.shell.LocalNavigator
import kotlinx.coroutines.launch

/** The task page: pushed on phones, the detail pane beside a list on wide windows. */
@Composable
fun TaskScreen(taskId: String) {
    val vm = hiltViewModel<TaskViewModel, TaskViewModel.Factory>(key = "task:$taskId") { it.create(taskId) }
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    // On expanded windows the task is the detail pane beside a list (ListDetailSceneStrategy shows two
    // panes from the expanded width): no back or close button there, as the adaptive guidance asks.
    val besideList = currentWindowAdaptiveInfo().windowSizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND)
    TaskContent(
        state = state,
        actions = vm,
        onBack = { nav.back() },
        onOpenTask = { nav.openTask(it) },
        onOpenBoard = { id, name -> nav.openBoard(id, name) },
        besideList = besideList,
    )
}

/** Which dialog or sheet the page shows. */
enum class TaskSheet { People, Labels, Due, DueTime, Start, Description, Move, Remind, RemindPick, Log, Estimate }

/** The stateless task page. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TaskContent(
    state: TaskUiState,
    actions: TaskActions,
    onBack: () -> Unit,
    onOpenTask: (String) -> Unit,
    onOpenBoard: (String, String?) -> Unit,
    besideList: Boolean = false,
    initialSheet: TaskSheet? = null,
) {
    val colors = TaskeniTheme.colors
    var sheet by rememberSaveable { mutableStateOf(initialSheet) }
    val scroll = TopAppBarDefaults.pinnedScrollBehavior()
    val d = state.detail
    Scaffold(
        modifier = Modifier.nestedScroll(scroll.nestedScrollConnection),
        containerColor = colors.page,
        topBar = {
            TaskTopBar(state, actions, besideList, onBack, onOpenBoard, onSheet = { sheet = it }, scroll = scroll)
        },
        bottomBar = {
            if (d != null && d.canEdit) CommentComposer(state, actions)
        },
    ) { padding ->
        when {
            d != null -> PullToRefreshBox(
                isRefreshing = state.refreshing,
                onRefresh = actions::refresh,
                modifier = Modifier.fillMaxSize().padding(padding).outsideCutout(),
            ) {
                TaskPage(state, d, actions, onOpenTask, onOpenBoard, onSheet = { sheet = it })
            }
            state.error != null -> Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                EmptyState(
                    icon = "triangle-alert",
                    title = if (state.error.notFound) "Couldn't open this task" else "Couldn't open ${state.taskId}",
                    message = state.error.message,
                    action = { Button(onClick = actions::refresh) { Text("Try again") } },
                )
            }
            else -> TaskSkeleton(Modifier.padding(padding))
        }
    }
    if (d != null) TaskSheets(sheet, state, d, actions, onClose = { sheet = null }, onSheet = { sheet = it })
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TaskTopBar(
    state: TaskUiState,
    actions: TaskActions,
    besideList: Boolean,
    onBack: () -> Unit,
    onOpenBoard: (String, String?) -> Unit,
    onSheet: (TaskSheet) -> Unit,
    scroll: androidx.compose.material3.TopAppBarScrollBehavior,
) {
    val d = state.detail
    val context = LocalContext.current
    val clipboard = LocalClipboard.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var menu by rememberSaveable { mutableStateOf(false) }
    TopAppBar(
        title = {
            Text(
                d?.key?.ifEmpty { null } ?: state.taskId,
                style = TaskeniTheme.type.key.copy(fontSize = MaterialTheme.typography.titleMedium.fontSize),
                color = TaskeniTheme.colors.secondary,
            )
        },
        navigationIcon = {
            // Beside a list the pane needs no way back (back, or Close task in the menu, closes it).
            if (!besideList) TipIconButton("Back", onClick = onBack) { LucideIcon("arrow-left", "Back") }
        },
        actions = {
            if (state.refreshing && d != null) {
                @OptIn(ExperimentalMaterial3ExpressiveApi::class)
                LoadingIndicator(Modifier.size(28.dp).semantics { contentDescription = "Refreshing" })
            }
            if (d != null) {
                Box {
                    TipIconButton("More", onClick = { menu = true }) { LucideIcon("ellipsis-vertical", "More") }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        d.url?.let { url ->
                            DropdownMenuItem(text = { Text("Copy link") }, leadingIcon = { LucideIcon("link", null, size = 20.dp) }, onClick = {
                                menu = false
                                scope.launch { clipboard.setClipEntry(ClipEntry(android.content.ClipData.newPlainText(d.key, url))) }
                                actions.copied()
                            })
                            DropdownMenuItem(text = { Text("Open on the web") }, leadingIcon = { LucideIcon("globe", null, size = 20.dp) }, onClick = {
                                menu = false
                                openUrl(context, url)
                            })
                            DropdownMenuItem(text = { Text("Share…") }, leadingIcon = { LucideIcon("share-2", null, size = 20.dp) }, onClick = {
                                menu = false
                                share(context, d.title, url)
                            })
                        }
                        DropdownMenuItem(text = { Text("Open ${d.board.ifEmpty { "board" }}") }, leadingIcon = { LucideIcon("columns-3", null, size = 20.dp) }, onClick = {
                            menu = false
                            onOpenBoard(d.boardId, d.board)
                        })
                        HorizontalDivider()
                        DropdownMenuItem(
                            text = { Text(if (state.reminder == null) "Remind me" else "Change reminder") },
                            leadingIcon = { LucideIcon("alarm-clock", null, size = 20.dp) },
                            onClick = { menu = false; onSheet(TaskSheet.Remind) },
                        )
                        if (d.canEdit && state.lists.isNotEmpty()) {
                            DropdownMenuItem(text = { Text("Move to list") }, leadingIcon = { LucideIcon("arrow-right", null, size = 20.dp) }, onClick = {
                                menu = false
                                onSheet(TaskSheet.Move)
                            })
                        }
                        DropdownMenuItem(text = { Text("Refresh") }, leadingIcon = { LucideIcon("rotate-ccw", null, size = 20.dp) }, onClick = {
                            menu = false
                            actions.refresh()
                        })
                        if (besideList) {
                            HorizontalDivider()
                            DropdownMenuItem(text = { Text("Close task") }, leadingIcon = { LucideIcon("x", null, size = 20.dp) }, onClick = {
                                menu = false
                                onBack()
                            })
                        }
                    }
                }
            }
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = TaskeniTheme.colors.page,
            scrolledContainerColor = MaterialTheme.colorScheme.surfaceContainer,
        ),
        scrollBehavior = scroll,
        modifier = Modifier.outsideCutout(),
    )
}

/** The page's sections; on a wide pane the properties and time move into a column beside them. */
@Composable
private fun TaskPage(
    state: TaskUiState,
    d: TaskDetail,
    actions: TaskActions,
    onOpenTask: (String) -> Unit,
    onOpenBoard: (String, String?) -> Unit,
    onSheet: (TaskSheet) -> Unit,
) {
    val fontScale = LocalDensity.current.fontScale
    var historyOpen by rememberSaveable { mutableStateOf(false) }
    // One saveable state for both layouts: resizing or folding between one and two columns keeps the place.
    val listState = rememberLazyListState()
    val sideState = rememberLazyListState()
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = maxWidth
        val columns = width >= 760.dp && fontScale < 1.5f
        val gutter = if (width >= 600.dp) 24.dp else 12.dp
        val sections: LazyListScope.(Boolean) -> Unit = { withProperties ->
            item("header", contentType = "header") {
                Section(gutter) { TaskHeader(state, d, actions, onOpenBoard, onOpenTask) }
            }
            if (withProperties) item("properties", contentType = "card") {
                Section(gutter) { PropertiesCard(state, d, actions, onSheet) }
            }
            item("description", contentType = "card") {
                Section(gutter) { DescriptionCard(d, onEdit = { onSheet(TaskSheet.Description) }) }
            }
            checklistItems(state, d, actions, gutter)
            if (withProperties) item("time", contentType = "card") {
                Section(gutter) { TimeCard(state, d, actions, onSheet) }
            }
            if (d.blockedBy.isNotEmpty()) item("blocked", contentType = "card") {
                Section(gutter) { RefsCard("Blocked by", "circle-alert", d.blockedBy, onOpenTask, showKeys = true) }
            }
            if (d.subtasks.isNotEmpty()) item("subtasks", contentType = "card") {
                Section(gutter) { RefsCard("Subtasks", "git-branch", d.subtasks, onOpenTask, showKeys = false, showProgress = true) }
            }
            if (d.files.isNotEmpty()) item("files", contentType = "card") {
                Section(gutter) { FilesCard(d.files) }
            }
            commentItems(state, d, actions, gutter)
            if (d.activity.isNotEmpty()) historyItems(d, historyOpen, { historyOpen = !historyOpen }, gutter)
            item("end") { Spacer(Modifier.height(24.dp)) }
        }
        if (columns) {
            Row(Modifier.fillMaxSize()) {
                LazyColumn(
                    Modifier.weight(1f).fillMaxHeight(),
                    state = listState,
                    contentPadding = PaddingValues(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) { sections(false) }
                LazyColumn(
                    Modifier.width(minOf(400.dp, width * 0.4f)).fillMaxHeight(),
                    state = sideState,
                    contentPadding = PaddingValues(top = 8.dp, bottom = 24.dp, end = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    item("properties", contentType = "card") { PropertiesCard(state, d, actions, onSheet, showTime = false) }
                    item("time", contentType = "card") { TimeCard(state, d, actions, onSheet) }
                }
            }
        } else {
            LazyColumn(
                Modifier.fillMaxSize(),
                state = listState,
                contentPadding = PaddingValues(vertical = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) { sections(true) }
        }
    }
}

/** A readable-width slot with the page's side padding. */
@Composable
internal fun Section(gutter: androidx.compose.ui.unit.Dp, content: @Composable () -> Unit) {
    Box(Modifier.padding(horizontal = gutter).readable().fillMaxWidth()) { content() }
}

/** Five grey property rows while the task loads (iOS `TaskLoadingList`). */
@Composable
private fun TaskSkeleton(modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    Column(
        modifier.fillMaxSize().padding(16.dp).clearAndSetSemantics { contentDescription = "Loading task" },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.readable().fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.width(140.dp).height(14.dp).clip(RoundedCornerShape(7.dp)).background(colors.raised))
            Box(Modifier.fillMaxWidth(0.8f).height(28.dp).clip(RoundedCornerShape(10.dp)).background(colors.raised))
            Spacer(Modifier.height(4.dp))
            TaskeniCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                    repeat(5) { i ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(20.dp).clip(CircleShape).background(colors.raised))
                            Spacer(Modifier.width(12.dp))
                            Box(Modifier.width(84.dp).height(12.dp).clip(RoundedCornerShape(6.dp)).background(colors.raised))
                            Spacer(Modifier.width(24.dp))
                            Box(Modifier.width((60 + i * 22).dp).height(12.dp).clip(RoundedCornerShape(6.dp)).background(colors.raised))
                        }
                    }
                }
            }
            TaskeniCard(Modifier.fillMaxWidth().height(96.dp)) {}
        }
    }
}

/** The empty detail pane on wide windows, before a task is picked. */
@Composable
fun TaskPlaceholder() {
    val colors = TaskeniTheme.colors
    Box(Modifier.fillMaxSize().background(colors.page), contentAlignment = Alignment.Center) {
        Column(
            Modifier.padding(32.dp).widthIn(max = 360.dp).semantics(mergeDescendants = true) {},
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(
                Modifier.size(88.dp).clip(RoundedCornerShape(28.dp)).background(colors.highlightFill),
                contentAlignment = Alignment.Center,
            ) {
                LucideIcon("square-check", null, tint = colors.highlight, size = 40.dp)
            }
            Spacer(Modifier.height(6.dp))
            Text(
                "Pick a task to see it here",
                style = MaterialTheme.typography.titleLarge,
                color = colors.ink,
                textAlign = TextAlign.Center,
                modifier = Modifier.semantics { heading() },
            )
            Text(
                "Its details, checklist, time and comments open beside the list.",
                style = MaterialTheme.typography.bodyMedium,
                color = colors.secondary,
                textAlign = TextAlign.Center,
            )
        }
    }
}

// ---- Opening things ----

/** Opens a web page in a Custom Tab, anything else with the app that handles it. */
internal fun openUrl(context: Context, url: String): Boolean = try {
    val uri = url.toUri()
    if (uri.scheme == "http" || uri.scheme == "https") {
        CustomTabsIntent.Builder().setShowTitle(true).build().launchUrl(context, uri)
    } else {
        context.startActivity(Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
    true
} catch (e: ActivityNotFoundException) {
    false
}

private fun share(context: Context, title: String, url: String) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_SUBJECT, title).putExtra(Intent.EXTRA_TEXT, url)
    runCatching { context.startActivity(Intent.createChooser(send, null)) }
}
