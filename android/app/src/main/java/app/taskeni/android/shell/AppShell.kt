package app.taskeni.android.shell

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Badge
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.adaptive.ExperimentalMaterial3AdaptiveApi
import androidx.compose.material3.adaptive.WindowAdaptiveInfo
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.material3.adaptive.layout.PaneScaffoldDirective
import androidx.compose.material3.adaptive.layout.calculatePaneScaffoldDirective
import androidx.compose.material3.adaptive.layout.calculatePaneScaffoldDirectiveWithTwoPanesOnMediumWidth
import androidx.compose.material3.adaptive.layout.defaultDragHandleSemantics
import androidx.compose.material3.LocalMinimumInteractiveComponentSize
import androidx.compose.material3.VerticalDragHandle
import androidx.compose.foundation.interaction.MutableInteractionSource
import app.taskeni.android.designsystem.columnResizeCursor
import androidx.compose.material3.adaptive.navigation3.ListDetailSceneStrategy
import androidx.compose.material3.adaptive.navigation3.rememberListDetailSceneStrategy
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteItem
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffold
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteType
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import androidx.window.core.layout.WindowSizeClass
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.OfflineNotice
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.WithTooltip
import app.taskeni.android.designsystem.handCursor
import app.taskeni.android.feature.board.BoardScreen
import app.taskeni.android.feature.boards.BoardsScreen
import app.taskeni.android.feature.home.HomeScreen
import app.taskeni.android.feature.inbox.InboxScreen
import app.taskeni.android.feature.mytasks.MyTasksScreen
import app.taskeni.android.feature.quickadd.QuickAddSheet
import app.taskeni.android.feature.search.SearchScreen
import app.taskeni.android.feature.settings.SettingsPageScreen
import app.taskeni.android.feature.settings.SettingsScreen
import app.taskeni.android.feature.signin.SignInScreen
import app.taskeni.android.feature.task.TaskPlaceholder
import app.taskeni.android.feature.task.TaskScreen
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.launch

/** The whole app: theme, then sign-in or the signed-in shell. */
@Composable
fun TaskeniRoot(vm: RootViewModel, keys: ShellKeyRouter? = null) {
    val session by vm.session.collectAsStateWithLifecycle()
    val appearance by vm.appearance.collectAsStateWithLifecycle()
    TaskeniTheme(appearance) {
        Surface(Modifier.fillMaxSize(), color = TaskeniTheme.colors.page) {
            when {
                !session.loaded -> Unit
                !session.isLinked -> SignInScreen()
                else -> MainShell(vm, keys)
            }
        }
    }
}

/** Quick add's state, owned by the shell so any screen (and links) can open it. */
data class QuickAddRequest(val boardId: String? = null, val listId: String? = null, val text: String? = null)

/** Keeps an open Quick add sheet open across rotation, folding, resizing and process death. */
private val QuickAddSaver = Saver<QuickAddRequest?, ArrayList<String?>>(
    save = { r -> r?.let { arrayListOf(it.boardId, it.listId, it.text) } },
    restore = { QuickAddRequest(it.getOrNull(0), it.getOrNull(1), it.getOrNull(2)) },
)

/**
 * The navigation component for a window: short bar on phones, collapsed rail on medium windows and on
 * short wide ones (a phone in landscape: the labelled rail would eat a third of the width), expanded
 * rail on tablets, Chromebooks and desktop windows.
 */
internal fun navigationTypeFor(sizeClass: WindowSizeClass): NavigationSuiteType = when {
    sizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND) &&
        sizeClass.isHeightAtLeastBreakpoint(WindowSizeClass.HEIGHT_DP_MEDIUM_LOWER_BOUND) -> NavigationSuiteType.WideNavigationRailExpanded
    sizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND) -> NavigationSuiteType.WideNavigationRailCollapsed
    else -> NavigationSuiteType.ShortNavigationBarCompact
}

/**
 * The list pane's width beside an open task: about 38% of the content area (window minus rail), within
 * [Metrics.listPaneMinWidth]…[Metrics.listPaneMaxWidth]. The task takes the rest.
 */
internal fun listPaneWidth(contentWidth: Dp): Dp =
    (contentWidth * 0.38f).coerceIn(Metrics.listPaneMinWidth, Metrics.listPaneMaxWidth)

/** Rough rail widths, for sizing the panes beside them. */
private fun railWidth(type: NavigationSuiteType): Dp = when (type) {
    NavigationSuiteType.WideNavigationRailExpanded -> 220.dp
    NavigationSuiteType.WideNavigationRailCollapsed -> 96.dp
    else -> 0.dp
}

/**
 * How panes split: Material's defaults (two panes from 840dp), plus two panes on a medium window held
 * like a book with a separating hinge (a foldable half open), each pane on one side of the fold.
 */
@OptIn(ExperimentalMaterial3AdaptiveApi::class)
internal fun paneDirective(info: WindowAdaptiveInfo, listWidth: Dp): PaneScaffoldDirective {
    val bookPosture = info.windowPosture.hingeList.any { it.isVertical && it.isSeparating }
    val base = if (bookPosture) calculatePaneScaffoldDirectiveWithTwoPanesOnMediumWidth(info) else calculatePaneScaffoldDirective(info)
    return base.copy(defaultPanePreferredWidth = listWidth)
}

@OptIn(ExperimentalMaterial3AdaptiveApi::class, ExperimentalMaterial3Api::class)
@Composable
fun MainShell(vm: RootViewModel, keys: ShellKeyRouter? = null) {
    // Everything here survives rotation, folding, window resizes and process death: each tab's back
    // stack (saveable NavKeys), the selected tab and an open Quick add sheet.
    val stacks: Map<Tab, NavBackStack<NavKey>> = Tab.entries.associateWith { rememberNavBackStack(it.root) }
    var tab by rememberSaveable { mutableStateOf(Tab.Home) }
    var quickAdd by rememberSaveable(stateSaver = QuickAddSaver) { mutableStateOf<QuickAddRequest?>(null) }
    val unread by vm.unread.collectAsStateWithLifecycle()
    val online by vm.online.collectAsStateWithLifecycle()
    val pending by vm.pending.collectAsStateWithLifecycle()
    val launch by vm.launch.collectAsStateWithLifecycle()
    val me by vm.me.collectAsStateWithLifecycle()
    val session by vm.session.collectAsStateWithLifecycle()
    val snackbar = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    val searchFocus = remember { MutableSharedFlow<Unit>(extraBufferCapacity = 1) }
    val fabs = remember { FabTracker() }

    val navigator = remember(stacks) {
        object : Navigator {
            override val currentTab: Tab get() = tab
            override fun select(tab: Tab) {
                if (tab == currentTab) {
                    // Tapping the current tab returns to its first page.
                    val s = stacks.getValue(tab)
                    while (s.size > 1) s.removeAt(s.lastIndex)
                }
                tabSetter(tab)
            }
            override fun push(key: NavKey) {
                val s = stacks.getValue(currentTab)
                if (s.lastOrNull() == key) return
                // A new task replaces the task beside a list instead of stacking tasks endlessly.
                if (key is TaskKey && s.lastOrNull() is TaskKey && s.size >= 2) s.removeAt(s.lastIndex)
                s.add(key)
            }
            override fun back() {
                val s = stacks.getValue(currentTab)
                if (s.size > 1) s.removeAt(s.lastIndex)
            }
            override fun quickAdd(boardId: String?, listId: String?, text: String?) { quickAdd = QuickAddRequest(boardId, listId, text) }
            override fun openPath(path: String) {
                // Only routes the app knows (links and notifications are untrusted input).
                val safe = LaunchIntents.safePath(path) ?: return
                val parts = safe.trim('/').split('/')
                when {
                    // A task on a board: Boards › board › task, so Back walks up to the board.
                    parts.size == 4 && parts[0] == "b" -> { showBoard(parts[1]); push(TaskKey(parts[3])) }
                    parts.size == 2 && parts[0] == "t" -> push(TaskKey(parts[1]))
                    parts.size == 2 && parts[0] == "b" -> showBoard(parts[1])
                    parts[0] == "inbox" -> tabSetter(Tab.Inbox)
                    parts[0] == "settings" -> push(SettingsKey)
                }
            }
            /** Boards tab with [id] on top: reuses the board if it's already in the stack. */
            private fun showBoard(id: String) {
                tabSetter(Tab.Boards)
                val s = stacks.getValue(Tab.Boards)
                val at = s.indexOfLast { it is BoardKey && it.id == id }
                if (at >= 0) while (s.size > at + 1) s.removeAt(s.lastIndex) else s.add(BoardKey(id))
            }
            private fun tabSetter(t: Tab) { tab = t }
        }
    }

    LaunchedEffect(launch) {
        when (val l = launch) {
            is LaunchRequest.Path -> navigator.openPath(l.path)
            is LaunchRequest.QuickAdd -> navigator.quickAdd(text = l.text)
            is LaunchRequest.Section -> applySection(l.name, navigator)
            null -> Unit
        }
        if (launch != null) vm.consumeLaunch()
    }

    LaunchedEffect(Unit) {
        vm.messages.messages.collect { m ->
            scope.launch {
                val result = snackbar.showSnackbar(m.text, m.actionLabel, withDismissAction = m.actionLabel == null, duration = if (m.actionLabel != null) SnackbarDuration.Long else SnackbarDuration.Short)
                if (result == SnackbarResult.ActionPerformed) m.action?.invoke()
            }
        }
    }

    val adaptive = currentWindowAdaptiveInfo()
    // Material 3 Expressive navigation: a short bar on phones, a collapsed wide rail on medium windows
    // (foldables, small tablets), the expanded wide rail with labels on tablets and desktop windows.
    val navType = navigationTypeFor(adaptive.windowSizeClass)
    val wide = navType != NavigationSuiteType.ShortNavigationBarCompact
    val density = LocalDensity.current
    val windowWidth = with(density) { LocalWindowInfo.current.containerSize.width.toDp() }
    val listWidth = listPaneWidth(windowWidth - railWidth(navType))
    val directive = remember(adaptive, listWidth) { paneDirective(adaptive, listWidth) }
    val listDetail = rememberListDetailSceneStrategy<NavKey>(
        directive = directive,
        // Two panes can be resized by dragging the handle between them (mouse: left-right cursor).
        paneExpansionDragHandle = { state ->
            val interaction = remember { MutableInteractionSource() }
            VerticalDragHandle(
                modifier = Modifier
                    .paneExpansionDraggable(state, LocalMinimumInteractiveComponentSize.current, interaction, state.defaultDragHandleSemantics())
                    .columnResizeCursor(),
                interactionSource = interaction,
            )
        },
    )

    // ---- Keyboard (see Shortcuts) ----
    val currentStack = stacks.getValue(tab)
    val twoPanes = directive.maxHorizontalPartitions > 1
    val runCommand by rememberUpdatedState { command: ShellCommand ->
        when (command) {
            ShellCommand.NewTask -> {
                val board = currentStack.lastOrNull { it is BoardKey } as? BoardKey
                navigator.quickAdd(boardId = board?.id)
                true
            }
            ShellCommand.Search -> {
                if (tab != Tab.Search) tab = Tab.Search
                searchFocus.tryEmit(Unit)
                true
            }
            is ShellCommand.SelectTab -> { navigator.select(command.tab); true }
            ShellCommand.Settings -> { navigator.openSettings(); true }
            ShellCommand.Refresh -> { vm.refreshNow(); true }
            ShellCommand.CloseDetail -> when {
                // A task beside its list closes; the list stays.
                twoPanes && currentStack.size >= 2 && currentStack.last() is TaskKey -> { navigator.back(); true }
                // On Home's first page Escape does nothing (unhandled it would mean Back and close the app).
                tab == Tab.Home && currentStack.size == 1 -> true
                // Elsewhere it keeps its system meaning (Back).
                else -> false
            }
        }
    }
    if (keys != null) {
        DisposableEffect(keys) {
            val handler: (ShellCommand) -> Boolean = { runCommand(it) }
            keys.handler = handler
            onDispose { if (keys.handler === handler) keys.handler = null }
        }
    }

    // ---- Back: "exit through Home". On another tab's first page, Back returns to Home first. ----
    NavigationBackHandler(
        state = rememberNavigationEventState(NavigationEventInfo.None),
        isBackEnabled = tab != Tab.Home && currentStack.size == 1,
        onBackCompleted = { tab = Tab.Home },
    )

    CompositionLocalProvider(
        LocalNavigator provides navigator,
        LocalAccount provides AccountInfo(me, session.workspaceName, session.demo),
        LocalSearchFocusRequests provides searchFocus,
        LocalFabTracker provides fabs,
    ) {
        NavigationSuiteScaffold(
            modifier = Modifier
                // Ctrl shortcuts first, before a focused field sees them (none of them edit text).
                .onPreviewKeyEvent { e ->
                    if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                    val native = e.nativeKeyEvent
                    val command = Shortcuts.match(native.keyCode, native.metaState, native.repeatCount)
                    if (command == null || command == ShellCommand.CloseDetail) false else runCommand(command)
                }
                // Escape last, so a focused field, menu or search box can use it first.
                .onKeyEvent { e ->
                    if (e.type != KeyEventType.KeyDown) return@onKeyEvent false
                    val native = e.nativeKeyEvent
                    Shortcuts.match(native.keyCode, native.metaState, native.repeatCount) == ShellCommand.CloseDetail &&
                        runCommand(ShellCommand.CloseDetail)
                },
            navigationSuiteType = navType,
            navigationItems = {
                Tab.entries.forEach { t ->
                    NavigationSuiteItem(
                        selected = t == tab,
                        onClick = { navigator.select(t) },
                        icon = { LucideIcon(t.icon, null) },
                        label = { Text(t.label) },
                        navigationSuiteType = navType,
                        badge = if (t == Tab.Inbox && unread > 0) ({ Badge { Text(if (unread > 99) "99+" else "$unread") } }) else null,
                        modifier = Modifier
                            .handCursor()
                            .semantics { if (t == Tab.Inbox && unread > 0) contentDescription = "Inbox, $unread unread" },
                    )
                }
            },
            primaryActionContent = {
                // On rails, New task lives at the top of the rail (phones use each page's FAB).
                if (wide) {
                    val expanded = navType == NavigationSuiteType.WideNavigationRailExpanded
                    WithTooltip("New task (Ctrl+N)") {
                        ExtendedFloatingActionButton(
                            onClick = { navigator.quickAdd() },
                            expanded = expanded,
                            icon = { LucideIcon("plus", if (expanded) null else "New task") },
                            text = { Text("New task") },
                            containerColor = MaterialTheme.colorScheme.primary,
                            contentColor = MaterialTheme.colorScheme.onPrimary,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp).handCursor(),
                        )
                    }
                }
            },
            containerColor = TaskeniTheme.colors.page,
        ) {
            Column(Modifier.fillMaxSize()) {
                // The strip takes the status bar inset itself, so pages below don't pad for it again.
                AnimatedVisibility(!online) { OfflineNotice(pending = pending) }
                val topConsumed = if (!online) Modifier.consumeWindowInsets(WindowInsets.safeDrawing.only(WindowInsetsSides.Top)) else Modifier
                Box(Modifier.weight(1f).then(topConsumed)) {
                    NavDisplay(
                        backStack = currentStack,
                        onBack = { navigator.back() },
                        sceneStrategies = listOf(SplitWhenUseful(listDetail)),
                        entryDecorators = listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()),
                        entryProvider = entryProvider {
                            entry<HomeKey>(metadata = ListDetailSceneStrategy.listPane()) { HomeScreen() }
                            entry<MyTasksKey>(metadata = ListDetailSceneStrategy.listPane(detailPlaceholder = { TaskPlaceholder() }) + SplitWhenUseful.marker) { MyTasksScreen() }
                            entry<InboxKey>(metadata = ListDetailSceneStrategy.listPane(detailPlaceholder = { TaskPlaceholder() }) + SplitWhenUseful.marker) { InboxScreen() }
                            entry<BoardsKey> { BoardsScreen() }
                            entry<SearchKey>(metadata = ListDetailSceneStrategy.listPane()) { SearchScreen() }
                            entry<BoardKey>(metadata = ListDetailSceneStrategy.listPane()) { BoardScreen(it.id, it.name, it.view) }
                            entry<TaskKey>(metadata = ListDetailSceneStrategy.detailPane() + SplitWhenUseful.marker) { TaskScreen(it.id) }
                            entry<SettingsKey> { SettingsScreen(onSignOut = { vm.signOut() }, onAppearance = vm::setAppearance) }
                            entry<SettingsPageKey> { SettingsPageScreen(it.page, onSignOut = { vm.signOut() }, onAppearance = vm::setAppearance) }
                        },
                    )
                    // Above the navigation bar or gesture area, the keyboard, and a phone page's FAB.
                    SnackbarHost(
                        snackbar,
                        Modifier
                            .align(Alignment.BottomCenter)
                            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal))
                            .padding(bottom = if (!wide && fabs.count > 0) Metrics.fabClearance else 0.dp),
                    )
                }
            }
        }
        quickAdd?.let { req ->
            QuickAddSheet(req.boardId, req.listId, req.text, onDismiss = { quickAdd = null })
        }
    }
}

/** Debug launch sections, as iOS `--section` (screenshots and UI tests). */
private fun applySection(name: String, nav: Navigator) {
    when (name) {
        "home" -> nav.select(Tab.Home)
        "mytasks" -> nav.select(Tab.MyTasks)
        "inbox" -> nav.select(Tab.Inbox)
        "search" -> nav.select(Tab.Search)
        "boards" -> nav.select(Tab.Boards)
        "board", "board-board" -> { nav.select(Tab.Boards); nav.push(BoardKey("b_marketing", "Marketing", "board")) }
        "board-list" -> { nav.select(Tab.Boards); nav.push(BoardKey("b_marketing", "Marketing", "list")) }
        "board-calendar" -> { nav.select(Tab.Boards); nav.push(BoardKey("b_marketing", "Marketing", "calendar")) }
        "task" -> { nav.select(Tab.Home); nav.push(TaskKey("t3")) }
        "quickadd" -> nav.quickAdd(text = "Write brief fri 3pm !high #Launch")
        "settings" -> nav.push(SettingsKey)
        else -> if (name.startsWith("settings.")) nav.push(SettingsPageKey(name.removePrefix("settings.")))
    }
}
