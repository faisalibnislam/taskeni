package app.taskeni.android.feature.board

import androidx.compose.ui.text.input.KeyboardCapitalization
import app.taskeni.android.designsystem.ModalButton
import app.taskeni.android.designsystem.TaskeniDialog
import app.taskeni.android.designsystem.rememberModalFocus
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.imePadding
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ButtonGroupDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.ToggleButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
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
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import app.taskeni.android.designsystem.BoardTile
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.isWide

/** Everything a board page can ask for. Defaults do nothing, so tests and previews pass only what they need. */
@Stable
interface BoardActions {
    fun back() {}
    fun openTask(id: String) {}
    fun newTask() {}
    fun refresh() {}
    fun toggleStar() {}
    fun selectView(view: BoardView) {}
    fun move(taskId: String, listId: String, index: Int?) {}
    fun setDone(taskId: String, done: Boolean) {}
    fun dueTomorrow(taskId: String) {}
    fun addCard(listId: String, title: String, due: String? = null) {}
    fun retryDraft(id: String) {}
    fun discardDraft(id: String) {}
    fun addList(name: String) {}
    fun renameList(listId: String, name: String) {}
    fun toggleFold(section: String) {}
    fun shiftMonth(by: Int) {}
    fun selectDay(iso: String) {}
    fun goToToday() {}
}

object NoBoardActions : BoardActions

/** A board (Board, List or Calendar view). [view] ("board", "list", "calendar") wins over the remembered one. */
@Composable
fun BoardScreen(boardId: String, name: String?, view: String?) {
    val vm = hiltViewModel<BoardViewModel, BoardViewModel.Factory>(key = "board:$boardId") { it.create(BoardArgs(boardId, name, view)) }
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle

    // Live updates while the board is on screen (20 s, backing off to 60 s), as iOS.
    LaunchedEffect(vm, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) { vm.poll() }
    }

    val actions = remember(vm, nav) {
        object : BoardActions {
            override fun back() = nav.back()
            override fun openTask(id: String) = nav.openTask(id)
            override fun newTask() = nav.quickAdd(boardId)
            override fun refresh() = vm.refresh()
            override fun toggleStar() = vm.toggleStar()
            override fun selectView(view: BoardView) = vm.selectView(view)
            override fun move(taskId: String, listId: String, index: Int?) = vm.move(taskId, listId, index)
            override fun setDone(taskId: String, done: Boolean) = vm.setDone(taskId, done)
            override fun dueTomorrow(taskId: String) = vm.dueTomorrow(taskId)
            override fun addCard(listId: String, title: String, due: String?) = vm.addCard(listId, title, due)
            override fun retryDraft(id: String) = vm.retryDraft(id)
            override fun discardDraft(id: String) = vm.discardDraft(id)
            override fun addList(name: String) = vm.addList(name)
            override fun renameList(listId: String, name: String) = vm.renameList(listId, name)
            override fun toggleFold(section: String) = vm.toggleFold(section)
            override fun shiftMonth(by: Int) = vm.shiftMonth(by)
            override fun selectDay(iso: String) = vm.selectDay(iso)
            override fun goToToday() = vm.goToToday()
        }
    }
    BoardContent(state, actions)
}

/** The stateless board page. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun BoardContent(state: BoardUiState, actions: BoardActions, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val wide = isWide()
    Scaffold(
        modifier = modifier.onPreviewKeyEvent { e -> boardKey(e, state.view, actions) },
        containerColor = colors.page,
        topBar = { BoardTopBar(state, actions) },
    ) { padding ->
        // The add-card composers sit low on the page: keep them above the keyboard.
        Column(Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding).imePadding().outsideCutout()) {
            BoardHeader(state, actions, wide)
            Box(Modifier.weight(1f).fillMaxWidth()) {
                when {
                    !state.loaded && state.error != null -> EmptyState(
                        "cloud-off", "Couldn't open ${state.name}", state.error,
                        Modifier.align(Alignment.Center),
                    ) { TextButton(onClick = actions::refresh) { Text("Try again") } }
                    !state.loaded || !state.viewResolved -> LoadingIndicator(
                        Modifier.align(Alignment.Center).size(56.dp).semantics { contentDescription = "Loading the board" },
                    )
                    else -> PullToRefreshBox(isRefreshing = state.refreshing, onRefresh = actions::refresh, modifier = Modifier.fillMaxSize()) {
                        Crossfade(state.view, label = "board view") { v ->
                            when (v) {
                                BoardView.Board -> BoardColumnsView(state, actions)
                                BoardView.List -> BoardListView(state, actions)
                                BoardView.Calendar -> BoardCalendarView(state, actions)
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun BoardTopBar(state: BoardUiState, actions: BoardActions) {
    val colors = TaskeniTheme.colors
    TopAppBar(
        navigationIcon = { TipIconButton("Back", onClick = actions::back) { LucideIcon("arrow-left", "Back") } },
        title = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                BoardTile(state.icon, state.colorHex, state.boardId, size = 32.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.semantics(mergeDescendants = true) { heading() }) {
                    Text(state.name, style = MaterialTheme.typography.titleLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (state.private) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            LucideIcon("lock", null, tint = colors.secondary, size = 12.dp)
                            Spacer(Modifier.width(4.dp))
                            Text("Private board", style = MaterialTheme.typography.labelMedium, color = colors.secondary, maxLines = 1)
                        }
                    }
                }
            }
        },
        actions = {
            // Refresh isn't on the bar: pull down, or Ctrl+R / F5 with a keyboard.
            val starLabel = if (state.starred) "Unstar board" else "Star board"
            TipIconButton(starLabel, onClick = actions::toggleStar, modifier = Modifier.semantics { stateDescription = if (state.starred) "Starred" else "Not starred" }) {
                val pop by animateFloatAsState(if (state.starred) 1f else 0.88f, MaterialTheme.motionScheme.fastSpatialSpec(), label = "star")
                LucideIcon(if (state.starred) "star-filled" else "star", starLabel, Modifier.graphicsLayer { scaleX = pop; scaleY = pop }, tint = if (state.starred) colors.warning else colors.secondary)
            }
            TipIconButton("New task (Ctrl+N)", onClick = actions::newTask) { LucideIcon("plus", "New task") }
        },
        colors = TopAppBarDefaults.topAppBarColors(containerColor = colors.page, scrolledContainerColor = MaterialTheme.colorScheme.surfaceContainer),
        modifier = Modifier.outsideCutout(),
    )
}

/** The view switcher, the description (wide windows) and any drafts that didn't save. */
@Composable
private fun BoardHeader(state: BoardUiState, actions: BoardActions, wide: Boolean) {
    val colors = TaskeniTheme.colors
    Column(Modifier.fillMaxWidth().padding(horizontal = if (wide) 24.dp else Metrics.gutter).padding(bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (wide && state.description.isNotEmpty()) {
            Text(state.description, style = MaterialTheme.typography.bodyMedium, color = colors.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        ViewSwitcher(state.view, actions::selectView, fill = !wide)
        AnimatedVisibility(state.drafts.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                state.drafts.forEach { d -> DraftRow(d, actions) }
            }
        }
    }
}

@Composable
private fun DraftRow(draft: Draft, actions: BoardActions) {
    val colors = TaskeniTheme.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = Metrics.touch)
            .background(colors.dangerFill, RoundedCornerShape(Metrics.rowRadius))
            .padding(start = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LucideIcon("triangle-alert", null, tint = colors.danger, size = 18.dp)
        Spacer(Modifier.width(8.dp))
        Column(Modifier.weight(1f).padding(vertical = 6.dp)) {
            Text("Not saved · ${draft.listName}", style = MaterialTheme.typography.labelMedium, color = colors.danger, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(draft.task.title, style = TaskeniTheme.type.taskNameSmall, color = colors.ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        TextButton(onClick = { actions.retryDraft(draft.id) }) { Text("Retry") }
        TipIconButton("Discard draft", onClick = { actions.discardDraft(draft.id) }) { LucideIcon("x", "Discard draft", tint = colors.secondary, size = 20.dp) }
    }
}

/**
 * The board's shortcuts: Ctrl+R or F5 refreshes, Ctrl+N adds a task, Ctrl+Shift+1/2/3 switch to
 * Board, List and Calendar (Ctrl+1…4 stay with the navigation), Page Up/Down change the month in
 * Calendar. One-shot actions ignore key repeat.
 */
internal fun boardKey(e: KeyEvent, view: BoardView, actions: BoardActions): Boolean {
    if (e.type != KeyEventType.KeyDown) return false
    val ctrl = e.isCtrlPressed || e.isMetaPressed
    val repeat = e.nativeKeyEvent.repeatCount > 0
    return when {
        e.key == Key.F5 || (ctrl && !e.isShiftPressed && e.key == Key.R) -> { if (!repeat) actions.refresh(); true }
        ctrl && !e.isShiftPressed && e.key == Key.N -> { if (!repeat) actions.newTask(); true }
        ctrl && e.isShiftPressed && e.key == Key.One -> { actions.selectView(BoardView.Board); true }
        ctrl && e.isShiftPressed && e.key == Key.Two -> { actions.selectView(BoardView.List); true }
        ctrl && e.isShiftPressed && e.key == Key.Three -> { actions.selectView(BoardView.Calendar); true }
        view == BoardView.Calendar && !ctrl && e.key == Key.PageUp -> { actions.shiftMonth(-1); true }
        view == BoardView.Calendar && !ctrl && e.key == Key.PageDown -> { actions.shiftMonth(1); true }
        else -> false
    }
}

/** Board / List / Calendar as a connected button group (M3 Expressive). */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun ViewSwitcher(selected: BoardView, onSelect: (BoardView) -> Unit, fill: Boolean, modifier: Modifier = Modifier) {
    val big = LocalDensity.current.fontScale > 1.4f
    val views = BoardView.entries
    Row(
        modifier.then(if (fill && !big) Modifier.fillMaxWidth() else Modifier.horizontalScroll(rememberScrollState())).selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween),
    ) {
        views.forEachIndexed { i, v ->
            ToggleButton(
                checked = v == selected,
                onCheckedChange = { onSelect(v) },
                modifier = (if (fill && !big) Modifier.weight(1f) else Modifier).handCursor().semantics { role = Role.RadioButton },
                shapes = when (i) {
                    0 -> ButtonGroupDefaults.connectedLeadingButtonShapes()
                    views.lastIndex -> ButtonGroupDefaults.connectedTrailingButtonShapes()
                    else -> ButtonGroupDefaults.connectedMiddleButtonShapes()
                },
            ) {
                if (!big) {
                    LucideIcon(v.icon, null, size = 18.dp)
                    Spacer(Modifier.size(ButtonDefaults.IconSpacing))
                }
                Text(v.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/** A one-field dialog: new list, rename list, a task on a calendar day. */
@Composable
internal fun NameDialog(title: String, label: String, confirm: String, initial: String = "", onDismiss: () -> Unit, onConfirm: (String) -> Unit) {
    var text by rememberSaveable { mutableStateOf(initial) }
    val focus = rememberModalFocus()
    val ok = text.isNotBlank() && text.trim() != initial.trim()
    TaskeniDialog(
        onDismissRequest = onDismiss,
        title = title,
        confirmButton = { ModalButton(confirm, onClick = { onConfirm(text.trim()) }, enabled = ok) },
        dismissButton = { ModalButton("Cancel", onClick = onDismiss) },
    ) {
        OutlinedTextField(
            value = text,
            onValueChange = { text = it.replace("\n", "") },
            label = { Text(label) },
            singleLine = true,
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { if (ok) onConfirm(text.trim()) }),
            modifier = Modifier.fillMaxWidth().focusRequester(focus),
        )
    }
}
