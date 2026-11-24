package app.taskeni.android.shell

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Badge
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.adaptive.ExperimentalMaterial3AdaptiveApi
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.material3.adaptive.navigation3.ListDetailSceneStrategy
import androidx.compose.material3.adaptive.navigation3.rememberListDetailSceneStrategy
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffold
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteItem
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteType
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.foundation.layout.padding
import androidx.window.core.layout.WindowSizeClass
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.navigation3.rememberViewModelStoreNavEntryDecorator
import androidx.navigation3.runtime.NavBackStack
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.runtime.rememberSaveableStateHolderNavEntryDecorator
import androidx.navigation3.ui.NavDisplay
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.OfflineNotice
import app.taskeni.android.designsystem.TaskeniTheme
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
import kotlinx.coroutines.launch

/** The whole app: theme, then sign-in or the signed-in shell. */
@Composable
fun TaskeniRoot(vm: RootViewModel) {
    val session by vm.session.collectAsStateWithLifecycle()
    val appearance by vm.appearance.collectAsStateWithLifecycle()
    TaskeniTheme(appearance) {
        Surface(Modifier.fillMaxSize(), color = TaskeniTheme.colors.page) {
            when {
                !session.loaded -> Unit
                !session.isLinked -> SignInScreen()
                else -> MainShell(vm)
            }
        }
    }
}

/** Quick add's state, owned by the shell so any screen (and links) can open it. */
data class QuickAddRequest(val boardId: String? = null, val listId: String? = null, val text: String? = null)

@OptIn(ExperimentalMaterial3AdaptiveApi::class, ExperimentalMaterial3Api::class)
@Composable
fun MainShell(vm: RootViewModel) {
    val stacks: Map<Tab, NavBackStack<NavKey>> = Tab.entries.associateWith { rememberNavBackStack(it.root) }
    var tab by rememberSaveable { mutableStateOf(Tab.Home) }
    var quickAdd by remember { mutableStateOf<QuickAddRequest?>(null) }
    val unread by vm.unread.collectAsStateWithLifecycle()
    val online by vm.online.collectAsStateWithLifecycle()
    val pending by vm.pending.collectAsStateWithLifecycle()
    val launch by vm.launch.collectAsStateWithLifecycle()
    val me by vm.me.collectAsStateWithLifecycle()
    val session by vm.session.collectAsStateWithLifecycle()
    val snackbar = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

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
                val parts = path.trim('/').split('/')
                when {
                    parts.size >= 4 && parts[0] == "b" && parts[2] == "t" -> push(TaskKey(parts[3]))
                    parts.size >= 2 && parts[0] == "t" -> push(TaskKey(parts[1]))
                    parts.size >= 2 && parts[0] == "b" -> { tabSetter(Tab.Boards); push(BoardKey(parts[1])) }
                    parts.firstOrNull() == "inbox" -> tabSetter(Tab.Inbox)
                    parts.firstOrNull() == "settings" -> push(SettingsKey)
                }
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
    val width = adaptive.windowSizeClass
    val navType = when {
        width.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND) -> NavigationSuiteType.WideNavigationRailExpanded
        width.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND) -> NavigationSuiteType.WideNavigationRailCollapsed
        else -> NavigationSuiteType.ShortNavigationBarCompact
    }
    val listDetail = rememberListDetailSceneStrategy<NavKey>()

    CompositionLocalProvider(LocalNavigator provides navigator, LocalAccount provides AccountInfo(me, session.workspaceName, session.demo)) {
        NavigationSuiteScaffold(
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
                        modifier = Modifier.semantics { if (t == Tab.Inbox && unread > 0) contentDescription = "Inbox, $unread unread" },
                    )
                }
            },
            primaryActionContent = {
                // On rails, New task lives at the top of the rail (phones use each page's FAB).
                if (navType != NavigationSuiteType.ShortNavigationBarCompact && navType != NavigationSuiteType.ShortNavigationBarMedium) {
                    val expanded = navType == NavigationSuiteType.WideNavigationRailExpanded
                    ExtendedFloatingActionButton(
                        onClick = { navigator.quickAdd() },
                        expanded = expanded,
                        icon = { LucideIcon("plus", if (expanded) null else "New task") },
                        text = { Text("New task") },
                        containerColor = MaterialTheme.colorScheme.primary,
                        contentColor = MaterialTheme.colorScheme.onPrimary,
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                    )
                }
            },
            containerColor = TaskeniTheme.colors.page,
        ) {
            Column(Modifier.fillMaxSize()) {
                AnimatedVisibility(!online) { OfflineNotice(pending = pending) }
                androidx.compose.foundation.layout.Box(Modifier.weight(1f)) {
                    NavDisplay(
                        backStack = stacks.getValue(tab),
                        onBack = { navigator.back() },
                        sceneStrategies = listOf(listDetail),
                        entryDecorators = listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()),
                        entryProvider = entryProvider {
                            entry<HomeKey>(metadata = ListDetailSceneStrategy.listPane()) { HomeScreen() }
                            entry<MyTasksKey>(metadata = ListDetailSceneStrategy.listPane(detailPlaceholder = { TaskPlaceholder() })) { MyTasksScreen() }
                            entry<InboxKey>(metadata = ListDetailSceneStrategy.listPane(detailPlaceholder = { TaskPlaceholder() })) { InboxScreen() }
                            entry<BoardsKey> { BoardsScreen() }
                            entry<SearchKey>(metadata = ListDetailSceneStrategy.listPane()) { SearchScreen() }
                            entry<BoardKey>(metadata = ListDetailSceneStrategy.listPane()) { BoardScreen(it.id, it.name, it.view) }
                            entry<TaskKey>(metadata = ListDetailSceneStrategy.detailPane()) { TaskScreen(it.id) }
                            entry<SettingsKey> { SettingsScreen(onSignOut = { vm.signOut() }, onAppearance = vm::setAppearance) }
                            entry<SettingsPageKey> { SettingsPageScreen(it.page, onSignOut = { vm.signOut() }, onAppearance = vm::setAppearance) }
                        },
                    )
                    SnackbarHost(snackbar, Modifier.align(androidx.compose.ui.Alignment.BottomCenter))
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

@Suppress("unused")
private val keepTypography = MaterialTheme
