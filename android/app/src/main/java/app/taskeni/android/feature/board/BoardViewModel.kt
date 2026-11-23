package app.taskeni.android.feature.board

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.BoardRepository
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.Change
import app.taskeni.android.data.HomeRepository
import app.taskeni.android.data.NewTask
import app.taskeni.android.data.TaskPatch
import app.taskeni.android.data.TaskRepository
import app.taskeni.android.data.Today
import app.taskeni.android.data.UserMessages
import app.taskeni.android.data.userText
import app.taskeni.android.domain.DueText
import app.taskeni.android.domain.QuickAdd
import app.taskeni.android.domain.QuickAddContext
import app.taskeni.android.domain.QuickAddLabel
import app.taskeni.android.domain.QuickAddMember
import app.taskeni.android.domain.QuickAddPriority
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.network.ApiException
import app.taskeni.android.session.Ids
import dagger.assisted.Assisted
import dagger.assisted.AssistedFactory
import dagger.assisted.AssistedInject
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.YearMonth

/** What the shell hands the board screen. */
data class BoardArgs(val id: String, val name: String? = null, val view: String? = null)

@Immutable
data class BoardUiState(
    val boardId: String,
    val name: String,
    val icon: String? = null,
    val colorHex: String? = null,
    val private: Boolean = false,
    val description: String = "",
    val starred: Boolean = false,
    val view: BoardView = BoardView.Board,
    /** The saved view has been read (nothing is drawn before, so the wrong view never flashes). */
    val viewResolved: Boolean = false,
    /** The board's detail is here (cached or fresh). */
    val loaded: Boolean = false,
    /** Set when the board couldn't load and nothing is cached. */
    val error: String? = null,
    val refreshing: Boolean = false,
    val today: String = Today.date().toString(),
    val built: BoardBuilt = EmptyBuilt,
    val calendar: CalendarModel? = null,
    /** Collapsed List-view sections (Done starts collapsed) and calendar parts. */
    val folded: Set<String> = setOf(ListSection.DONE_SECTION),
    val drafts: List<Draft> = emptyList(),
)

val EmptyBuilt = BoardBuilt(emptyList(), emptyList(), emptyMap(), emptyList(), emptyList(), 0)

/** A board's header facts from Home/Boards, shown before the board itself has loaded. */
private data class Glance(val name: String?, val icon: String?, val colorHex: String?, val private: Boolean, val starred: Boolean)

private data class Local(
    val view: BoardView = BoardView.Board,
    val viewResolved: Boolean = false,
    val refreshing: Boolean = false,
    val error: String? = null,
    val folded: Set<String> = setOf(ListSection.DONE_SECTION),
    val month: YearMonth? = null,
    val selected: String? = null,
    val drafts: List<Draft> = emptyList(),
    val starOverride: Boolean? = null,
)

/**
 * One board (Board, List and Calendar views), as iOS `BoardStore`: reads the cached board, refreshes on
 * open and polls while visible, groups the tasks per view off the main thread, and sends moves, adds and
 * completions through the repositories (optimistic everywhere).
 */
@HiltViewModel(assistedFactory = BoardViewModel.Factory::class)
class BoardViewModel @AssistedInject constructor(
    @Assisted private val args: BoardArgs,
    private val boards: BoardRepository,
    private val directory: BoardsRepository,
    private val home: HomeRepository,
    private val tasks: TaskRepository,
    private val prefs: BoardViewPrefs,
    private val messages: UserMessages,
) : ViewModel() {

    @AssistedFactory
    interface Factory {
        fun create(args: BoardArgs): BoardViewModel
    }

    val boardId: String get() = args.id

    private val detail: Flow<BoardDetail?> = boards.board(args.id)
    private val today: Flow<String> = home.home.map { it?.today ?: Today.date().toString() }.distinctUntilChanged()
    private val pending = MutableStateFlow<List<PendingAdd>>(emptyList())
    private val local = MutableStateFlow(Local())

    @Volatile private var lastDetail: BoardDetail? = null
    @Volatile private var lastBuilt: BoardBuilt? = null
    @Volatile private var lastToday: String = Today.date().toString()

    private val glance: Flow<Glance?> = combine(home.home, directory.boards) { h, b ->
        h?.boards?.firstOrNull { it.id == args.id }?.let { Glance(it.name, it.icon, it.colorHex, it.private, it.starred) }
            ?: b?.boards?.firstOrNull { it.id == args.id }?.let { Glance(it.name, it.icon, it.colorHex, it.private, it.starred) }
    }.distinctUntilChanged()

    /** The heavy part (grouping every task), redone only when the board, today or pending adds change. */
    private val built: Flow<Pair<BoardDetail, BoardBuilt>?> = combine(detail, today, pending) { d, t, p ->
        lastToday = t
        d?.let { it to BoardBuilder.build(it, t, p) }
    }.flowOn(Dispatchers.Default)

    val state: StateFlow<BoardUiState> = combine(built, local, glance, today) { b, l, g, t ->
        val d = b?.first
        lastDetail = d
        lastBuilt = b?.second
        val bb = b?.second ?: EmptyBuilt
        val month = l.month ?: YearMonth.from(LocalDate.parse(t))
        val selected = l.selected ?: t
        BoardUiState(
            boardId = args.id,
            name = d?.name?.ifEmpty { null } ?: g?.name ?: args.name ?: "Board",
            icon = d?.icon ?: g?.icon,
            colorHex = d?.colorHex ?: g?.colorHex,
            private = d?.private ?: g?.private ?: false,
            description = d?.description.orEmpty().trim(),
            starred = l.starOverride ?: g?.starred ?: false,
            view = l.view,
            viewResolved = l.viewResolved,
            loaded = d != null,
            error = if (d == null) l.error else null,
            refreshing = l.refreshing,
            today = t,
            built = bb,
            calendar = if (d != null) BoardBuilder.calendar(month, selected, t, bb.byDay, bb.undated) else null,
            folded = l.folded,
            drafts = l.drafts,
        )
    }.flowOn(Dispatchers.Default)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), BoardUiState(args.id, args.name ?: "Board", view = BoardView.of(args.view) ?: BoardView.Board))

    private var refreshJob: Job? = null

    init {
        viewModelScope.launch {
            val requested = BoardView.of(args.view)
            val view = requested ?: prefs.get(args.id) ?: BoardView.Board
            local.update { it.copy(view = view, viewResolved = true) }
            if (requested != null) prefs.set(args.id, requested)
        }
        refresh(quietly = true)
    }

    // ---- Loading ----

    /** Reloads the board. [quietly] skips the pull-to-refresh spinner (on open, after edits). */
    fun refresh(quietly: Boolean = false) {
        if (refreshJob?.isActive == true) return
        refreshJob = viewModelScope.launch {
            if (!quietly) local.update { it.copy(refreshing = true) }
            try {
                boards.refresh(args.id)
                local.update { it.copy(error = null) }
            } catch (e: ApiException) {
                if (detail.first() == null) local.update { it.copy(error = e.userText()) } else if (!quietly) messages.error(e)
            } finally {
                local.update { it.copy(refreshing = false) }
            }
        }
    }

    /** Keeps the board current while it's on screen (call from a lifecycle-bound coroutine). */
    suspend fun poll() = boards.poll(args.id)

    // ---- View and chrome ----

    fun selectView(view: BoardView) {
        if (local.value.view == view) return
        local.update { it.copy(view = view) }
        viewModelScope.launch { prefs.set(args.id, view) }
    }

    fun toggleFold(section: String) = local.update { l -> l.copy(folded = if (section in l.folded) l.folded - section else l.folded + section) }

    fun toggleStar() {
        val next = !state.value.starred
        local.update { it.copy(starOverride = next) }
        viewModelScope.launch {
            try {
                directory.setStarred(args.id, next)
            } catch (e: ApiException) {
                local.update { it.copy(starOverride = !next) }
                messages.error(e)
            }
        }
    }

    // ---- Calendar ----

    fun shiftMonth(by: Int) = local.update { l ->
        val month = (l.month ?: YearMonth.from(LocalDate.parse(lastToday))).plusMonths(by.toLong())
        l.copy(month = month, selected = BoardBuilder.selectionAfterPaging(month, lastToday))
    }

    fun selectDay(iso: String) = local.update { it.copy(selected = iso, month = YearMonth.from(LocalDate.parse(iso))) }

    fun goToToday() = local.update { it.copy(month = null, selected = null) }

    // ---- Edits ----

    /** Moves a card to [index] in [listId] (null = the end). Ignores drops that change nothing. */
    fun move(taskId: String, listId: String, index: Int?) {
        if (taskId.startsWith(PENDING)) return
        val columns = lastBuilt?.columns ?: return
        val at = BoardBuilder.effectiveMove(columns, taskId, listId, index) ?: return
        val key = columns.firstNotNullOfOrNull { c -> c.cards.firstOrNull { it.id == taskId } }?.key ?: "the task"
        viewModelScope.launch {
            try {
                boards.move(args.id, taskId, listId, at)
            } catch (e: ApiException) {
                messages.show("Couldn't move $key. ${e.userText()}")
            }
        }
    }

    fun setDone(taskId: String, done: Boolean) {
        if (taskId.startsWith(PENDING)) return
        viewModelScope.launch {
            try {
                tasks.setDone(taskId, done)
                if (done) messages.show("Marked done", "Undo") { runCatching { tasks.setDone(taskId, false) } }
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    /** Swipe left in the List view: due tomorrow, with Undo. */
    fun dueTomorrow(taskId: String) {
        if (taskId.startsWith(PENDING)) return
        val task = lastDetail?.tasks?.firstOrNull { it.id == taskId } ?: return
        val tomorrow = DueText.add(1, lastToday)
        viewModelScope.launch {
            try {
                tasks.update(taskId, TaskPatch(dueDate = Change(tomorrow)))
                messages.show("Due tomorrow", "Undo") {
                    runCatching { tasks.update(taskId, TaskPatch(dueDate = Change(task.dueDate), dueTime = Change(task.dueTime))) }
                }
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    /**
     * Adds a task to [listId] from a composer line. The line is read as Quick add does (dates, times,
     * !priority, @people, #labels); [due] (Calendar's day) wins over a date in the text. A failed add
     * stays on the board as a draft with Retry.
     */
    fun addCard(listId: String, text: String, due: String? = null) {
        val line = text.replace('\n', ' ').trim()
        if (line.isEmpty()) return
        val d = lastDetail
        val ctx = QuickAddContext(
            lastToday,
            members = d?.people?.map { QuickAddMember(it.id, it.name, it.email) },
            labels = d?.labels?.map { QuickAddLabel(it.id, it.name) },
        )
        val parsed = QuickAdd.parse(line, ctx)
        val labelNames = parsed.labelIds.mapNotNull { id -> d?.labels?.firstOrNull { it.id == id }?.name }
        val task = NewTask(
            board = args.id,
            title = parsed.title.ifBlank { line },
            list = listId,
            assignees = parsed.assigneeIds.ifEmpty { null },
            dueDate = due ?: parsed.dueDate,
            dueTime = parsed.dueTime,
            priority = parsed.priority.takeIf { it != QuickAddPriority.NONE }?.raw,
            labels = labelNames.ifEmpty { null },
        )
        send(task, Ids.make("ck"))
    }

    fun retryDraft(id: String) {
        val draft = local.value.drafts.firstOrNull { it.id == id } ?: return
        local.update { l -> l.copy(drafts = l.drafts.filter { it.id != id }) }
        send(draft.task, draft.clientKey)
    }

    fun discardDraft(id: String) = local.update { l -> l.copy(drafts = l.drafts.filter { it.id != id }) }

    private fun send(task: NewTask, clientKey: String) {
        val p = PendingAdd("$PENDING$clientKey", task, clientKey)
        pending.update { it + p }
        viewModelScope.launch {
            try {
                val created = tasks.create(task, clientKey)
                if (created == null) {
                    messages.show("You're offline. The task is added when you're back online.")
                } else {
                    runCatching { boards.refresh(args.id) }
                }
            } catch (e: ApiException) {
                val listName = lastDetail?.lists?.firstOrNull { it.id == task.list }?.name.orEmpty()
                local.update { l -> l.copy(drafts = l.drafts + Draft(clientKey, task, clientKey, listName)) }
                messages.show("Couldn't add the task. Your draft is kept on this board.")
            } finally {
                pending.update { list -> list.filter { it.tempId != p.tempId } }
            }
        }
    }

    fun addList(name: String) {
        val n = name.trim()
        if (n.isEmpty()) return
        viewModelScope.launch {
            try {
                boards.addList(args.id, n)
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    fun renameList(listId: String, name: String) {
        val n = name.trim()
        if (n.isEmpty()) return
        viewModelScope.launch {
            try {
                boards.renameList(args.id, listId, n)
            } catch (e: ApiException) {
                runCatching { boards.refresh(args.id) }
                messages.error(e)
            }
        }
    }

    companion object {
        const val PENDING = "pending-"
    }
}
