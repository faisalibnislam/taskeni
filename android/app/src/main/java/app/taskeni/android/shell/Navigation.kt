package app.taskeni.android.shell

import androidx.compose.runtime.Stable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.navigation3.runtime.NavKey
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.serialization.Serializable

/*
 * Navigation 3 keys. Each top-level tab has its own back stack; pages are pushed onto the current one.
 * On wide windows a list page (Home, My tasks, Inbox, a board, Search) and a task sit side by side
 * (ListDetailSceneStrategy); on phones the task is pushed full screen.
 */

/** The five top-level places (navigation bar on phones, rail on tablets and Chromebooks). */
enum class Tab(val label: String, val icon: String, val root: NavKey) {
    Home("Home", "house", HomeKey),
    MyTasks("My tasks", "circle-check", MyTasksKey),
    Inbox("Inbox", "inbox", InboxKey),
    Boards("Boards", "layout-grid", BoardsKey),
    Search("Search", "search", SearchKey),
}

@Serializable data object HomeKey : NavKey
@Serializable data object MyTasksKey : NavKey
@Serializable data object InboxKey : NavKey
@Serializable data object BoardsKey : NavKey
@Serializable data object SearchKey : NavKey

/** A board; [view] is "board", "list" or "calendar" (Table and Timeline come in phase 2). */
@Serializable data class BoardKey(val id: String, val name: String? = null, val view: String? = null) : NavKey

/** A task by id or key (TSK-12). */
@Serializable data class TaskKey(val id: String) : NavKey

@Serializable data object SettingsKey : NavKey

/** A Settings sub-page ("profile", "security", "notifications", "appearance", "workspace", …). */
@Serializable data class SettingsPageKey(val page: String) : NavKey

/**
 * What screens call to move around. Provided by the shell through [LocalNavigator]; screens never hold
 * back stacks themselves.
 */
@Stable
interface Navigator {
    val currentTab: Tab
    fun select(tab: Tab)
    fun push(key: NavKey)
    fun back()
    fun openTask(id: String) = push(TaskKey(id))
    fun openBoard(id: String, name: String? = null, view: String? = null) = push(BoardKey(id, name, view))
    fun openSettings(page: String? = null) = push(if (page == null) SettingsKey else SettingsPageKey(page))
    /** Quick add, optionally on a board (and list). */
    fun quickAdd(boardId: String? = null, listId: String? = null, text: String? = null)
    /** Opens a web-style path from a notification or link: /b/<board>/t/<task>, /inbox, … */
    fun openPath(path: String)
}

val LocalNavigator = staticCompositionLocalOf<Navigator> { error("No Navigator") }

/**
 * Emits when the Search field should take focus (Ctrl+K or Ctrl+F, also while Search is already
 * open). The Search screen collects it: `LaunchedEffect(Unit) { requests.collect { focus.requestFocus() } }`.
 */
val LocalSearchFocusRequests = staticCompositionLocalOf<Flow<Unit>> { emptyFlow() }
