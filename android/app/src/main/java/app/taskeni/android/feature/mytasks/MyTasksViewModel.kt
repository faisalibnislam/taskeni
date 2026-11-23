package app.taskeni.android.feature.mytasks

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.AppRefresher
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.HomeRepository
import app.taskeni.android.data.userText
import app.taskeni.android.feature.home.TaskQuickActions
import app.taskeni.android.feature.home.WorkTask
import app.taskeni.android.feature.home.localToday
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.MyHomeData
import app.taskeni.android.model.Person
import app.taskeni.android.network.ApiException
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.time.LocalDate
import javax.inject.Inject

@Immutable
data class BoardOption(val id: String, val name: String)

@Immutable
data class MyTasksUiState(
    val loaded: Boolean = false,
    val error: String? = null,
    val refreshing: Boolean = false,
    val today: String = LocalDate.now().toString(),
    val groups: List<TaskGroup> = emptyList(),
    val completed: List<WorkTask> = emptyList(),
    val boardsLine: String = "",
    val counts: String? = null,
    val filter: MyTasksFilter = MyTasksFilter(),
    val boards: List<BoardOption> = emptyList(),
) {
    val filtered: Boolean get() = filter.active > 0
    val empty: Boolean get() = loaded && groups.isEmpty()
}

private data class Flags(val refreshing: Boolean = false, val error: String? = null, val overrides: Map<String, Boolean> = emptyMap())

@HiltViewModel
class MyTasksViewModel @Inject constructor(
    private val home: HomeRepository,
    private val boards: BoardsRepository,
    private val refresher: AppRefresher,
    private val actions: TaskQuickActions,
    private val prefs: MyTasksPrefs,
) : ViewModel() {
    private val flags = MutableStateFlow(Flags())

    val state: StateFlow<MyTasksUiState> = combine(home.home, home.myHome, boards.people, prefs.filter, flags) { h, m, people, filter, f ->
        MyTasksBuilder.build(h, m, people.orEmpty(), filter, f.refreshing, f.error, f.overrides)
    }
        .flowOn(Dispatchers.Default)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), MyTasksUiState(filter = prefs.filter.value))

    init {
        viewModelScope.launch { load() }
    }

    private suspend fun load() {
        try {
            coroutineScope { listOf(async { home.refresh() }, async { home.refreshMine() }).awaitAll() }
            flags.update { it.copy(error = null) }
        } catch (e: ApiException.SignedOut) {
            refresher.refreshNow { throw e }
        } catch (e: ApiException) {
            if (home.home.first() == null) flags.update { it.copy(error = e.userText()) }
        }
        if (boards.people.first() == null) runCatching { boards.refreshPeople() }
    }

    fun retry() {
        flags.update { it.copy(error = null) }
        viewModelScope.launch { load() }
    }

    fun refresh() {
        viewModelScope.launch {
            flags.update { it.copy(refreshing = true) }
            refresher.refreshNow {
                coroutineScope { listOf(async { home.refresh() }, async { home.refreshMine() }).awaitAll() }
                flags.update { it.copy(error = null) }
            }
            flags.update { it.copy(refreshing = false) }
        }
    }

    fun setFilter(f: MyTasksFilter) = prefs.set(f)
    fun clearFilters() = prefs.set(prefs.filter.value.copy(board = "", priority = ""))

    /** Checks off (or reopens) a task. It stays in Home's lists marked done, so it moves to "Completed today" at once. */
    fun setDone(task: WorkTask, done: Boolean) {
        flags.update { it.copy(overrides = it.overrides + (task.id to done)) }
        viewModelScope.launch {
            actions.setDone(task.id, done)
            // Reopening one that came only from My work needs Home's lists to bring it back.
            if (!done) runCatching { home.refresh() }
            runCatching { home.refreshMine() }
        }
    }

    fun reschedule(task: WorkTask, to: String?) {
        val today = state.value.today
        viewModelScope.launch {
            actions.reschedule(task.id, task.row.dueDate, task.row.dueTime, to, today)
            // The task changes group (Overdue → Today …): the server's buckets are the truth.
            runCatching { home.refresh() }
        }
    }

    fun setPriority(task: WorkTask, priority: String) {
        viewModelScope.launch { actions.setPriority(task.id, priority) }
    }

    fun link(task: WorkTask): String = actions.link(task.boardId, task.ref)
    fun linkCopied() = actions.linkCopied()
}

object MyTasksBuilder {
    fun build(
        h: HomeData?,
        m: MyHomeData?,
        people: List<Person>,
        filter: MyTasksFilter,
        refreshing: Boolean = false,
        error: String? = null,
        overrides: Map<String, Boolean> = emptyMap(),
        localDay: String = localToday(),
    ): MyTasksUiState {
        if (h == null) return MyTasksUiState(loaded = false, error = error, refreshing = refreshing, filter = filter)
        val me = h.me?.id
        val byId = (people + listOfNotNull(h.me)).associateBy { it.id }
        val boardOptions = h.boards.map { BoardOption(it.id, it.name) }
        // A filter on a board that's gone would hide everything: drop it.
        val effective = if (filter.board.isNotEmpty() && boardOptions.none { it.id == filter.board }) filter.copy(board = "") else filter
        val groups = MyTasksModel.groups(h, effective, byId, me)
        return MyTasksUiState(
            loaded = true,
            refreshing = refreshing,
            today = h.today,
            groups = groups,
            completed = MyTasksModel.completedToday(h, m, byId, me, overrides, localDay = localDay),
            boardsLine = MyTasksModel.boardsLine(groups),
            counts = MyTasksModel.counts(h),
            filter = effective,
            boards = boardOptions,
        )
    }
}
