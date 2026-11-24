package app.taskeni.android.feature.quickadd

import android.content.Context
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.Stable
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.BoardRepository
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.Connectivity
import app.taskeni.android.data.TaskRepository
import app.taskeni.android.data.UserMessages
import app.taskeni.android.domain.DueText
import app.taskeni.android.domain.QuickAdd
import app.taskeni.android.domain.QuickAddContext
import app.taskeni.android.domain.QuickAddLabel
import app.taskeni.android.domain.QuickAddMember
import app.taskeni.android.domain.QuickAddPriority
import app.taskeni.android.domain.QuickAddResult
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardsEntry
import app.taskeni.android.model.Person
import app.taskeni.android.session.Ids
import app.taskeni.android.session.SessionStore
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import javax.inject.Inject
import javax.inject.Singleton

private val Context.quickAddStore: DataStore<Preferences> by preferencesDataStore(name = "quickadd")

/** Quick add's own device setting: the board used last, the default next time. */
@Singleton
class QuickAddPrefs @Inject constructor(@ApplicationContext private val context: Context, private val session: SessionStore) {
    private fun key() = stringPreferencesKey("last_board:" + session.state.value.accountKey)
    val lastBoard: Flow<String?> get() = context.quickAddStore.data.map { it[key()] }
    suspend fun setLastBoard(id: String) { context.quickAddStore.edit { it[key()] = id } }
}

/** Where quick add sends a task, and what it reads to understand the line. */
@Stable
interface QuickAddSource {
    val boards: Flow<List<BoardsEntry>?>
    val people: Flow<List<Person>?>
    val online: Flow<Boolean>
    fun board(id: String): Flow<BoardDetail?>
    suspend fun refreshBoards()
    suspend fun refreshPeople()
    suspend fun refreshBoard(id: String)
    suspend fun lastBoard(): String?
    suspend fun setLastBoard(id: String)
    /** Null when it was queued to send later. */
    suspend fun create(task: app.taskeni.android.data.NewTask, clientKey: String): app.taskeni.android.model.TaskSummary?
}

@Singleton
class RepositoryQuickAddSource @Inject constructor(
    private val boardsRepo: BoardsRepository,
    private val boardRepo: BoardRepository,
    private val tasks: TaskRepository,
    private val prefs: QuickAddPrefs,
    connectivity: Connectivity,
) : QuickAddSource {
    override val boards = boardsRepo.boards.map { it?.boards }
    override val people = boardsRepo.people
    override val online: Flow<Boolean> = connectivity.online
    override fun board(id: String) = boardRepo.board(id)
    override suspend fun refreshBoards() = boardsRepo.refresh()
    override suspend fun refreshPeople() = boardsRepo.refreshPeople()
    override suspend fun refreshBoard(id: String) { boardRepo.refresh(id) }
    override suspend fun lastBoard() = prefs.lastBoard.first()
    override suspend fun setLastBoard(id: String) = prefs.setLastBoard(id)
    override suspend fun create(task: app.taskeni.android.data.NewTask, clientKey: String) = tasks.create(task, clientKey)
}

@Immutable
data class QuickAddUiState(
    val line: TextFieldValue = TextFieldValue(""),
    val description: String = "",
    val showDescription: Boolean = false,
    val boards: List<BoardsEntry> = emptyList(),
    val boardId: String? = null,
    val listId: String? = null,
    val parsed: QuickAddResult? = null,
    val due: QuickDue? = null,
    val priority: QuickAddPriority? = null,
    val keepAdding: Boolean = false,
    val sending: Boolean = false,
    val error: String? = null,
    /** "Added TSK-41" while adding several in a row. */
    val added: String? = null,
    val online: Boolean = true,
    val today: String = DueText.local(),
    val loadingBoards: Boolean = false,
) {
    val board: BoardsEntry? get() = boards.firstOrNull { it.id == boardId }
    val list: app.taskeni.android.model.BoardListRef? get() = board?.lists?.firstOrNull { it.id == listId }
    val canCreate: Boolean get() = line.text.isNotBlank() && boardId != null && !sending
}

/** What the sheet tells its host. */
sealed interface QuickAddEvent {
    data object Close : QuickAddEvent
    data object Success : QuickAddEvent
    data object Failure : QuickAddEvent
}

@Stable
interface QuickAddActions {
    fun onText(value: TextFieldValue) {}
    fun onDescription(text: String) {}
    fun showDescription() {}
    fun pickBoard(id: String) {}
    fun pickList(id: String?) {}
    fun pickDue(due: QuickDue?) {}
    fun pickPriority(priority: QuickAddPriority?) {}
    fun setKeepAdding(on: Boolean) {}
    fun create(onOpen: (String) -> Unit = {}) {}

    object Preview : QuickAddActions
}

/**
 * Quick add's state. It lives as long as the activity, so an unfinished line is still there the next
 * time the sheet opens (iOS keeps the draft too) and after rotation, folding or resizing; [open]
 * applies each new request. The line and description are also kept in [SavedStateHandle], so a draft
 * survives the system ending the app in the background.
 */
@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class QuickAddViewModel @Inject constructor(
    private val source: RepositoryQuickAddSource,
    private val messages: UserMessages,
    savedState: SavedStateHandle,
) : ViewModel(), QuickAddActions {
    private val logic = QuickAddLogic(source, messages, viewModelScope, savedState)
    val state: StateFlow<QuickAddUiState> = logic.state
    val events: Flow<QuickAddEvent> = logic.events

    fun open(boardId: String?, listId: String?, text: String?) = logic.open(boardId, listId, text)
    override fun onText(value: TextFieldValue) = logic.onText(value)
    override fun onDescription(text: String) = logic.onDescription(text)
    override fun showDescription() = logic.showDescription()
    override fun pickBoard(id: String) = logic.pickBoard(id)
    override fun pickList(id: String?) = logic.pickList(id)
    override fun pickDue(due: QuickDue?) = logic.pickDue(due)
    override fun pickPriority(priority: QuickAddPriority?) = logic.pickPriority(priority)
    override fun setKeepAdding(on: Boolean) = logic.setKeepAdding(on)
    override fun create(onOpen: (String) -> Unit) = logic.create(onOpen)
}

/** The view model's logic over a [QuickAddSource], so tests can drive it with a fake. */
class QuickAddLogic(
    private val source: QuickAddSource,
    private val messages: UserMessages,
    private val scope: kotlinx.coroutines.CoroutineScope,
    /** Where the draft is kept across process death (the view model's handle; null in tests). */
    private val saved: SavedStateHandle? = null,
    private val newKey: () -> String = { Ids.make("ck") },
) {
    private val _state = MutableStateFlow(QuickAddUiState())
    val state: StateFlow<QuickAddUiState> = _state.asStateFlow()
    private val _events = Channel<QuickAddEvent>(Channel.BUFFERED)
    val events: Flow<QuickAddEvent> = _events.receiveAsFlow()

    private val boardId = MutableStateFlow<String?>(null)
    private var members: List<QuickAddMember>? = null
    private var labels: List<QuickAddLabel>? = null
    /** Reused while the same line goes to the same board, so a retry never makes a second task. */
    private var retry: Triple<String, String, String>? = null
    private var watching: Job? = null

    init {
        saved?.let { handle ->
            val line = handle.get<String>(SAVED_LINE).orEmpty()
            val description = handle.get<String>(SAVED_DESCRIPTION).orEmpty()
            if (line.isNotEmpty() || description.isNotEmpty()) {
                _state.update { it.copy(line = TextFieldValue(line, TextRange(line.length)), description = description, showDescription = description.isNotEmpty()) }
            }
            scope.launch {
                _state.map { it.line.text to it.description }.distinctUntilChanged().collect { (l, d) ->
                    handle[SAVED_LINE] = l
                    handle[SAVED_DESCRIPTION] = d
                }
            }
        }
        scope.launch { source.boards.collect { b -> _state.update { it.copy(boards = ordered(b.orEmpty())) }; if (_state.value.boardId == null) resolveBoard(null) } }
        scope.launch { source.people.collect { p -> members = p?.map { QuickAddMember(it.id, it.name, it.email) }; reparse() } }
        scope.launch { source.online.collect { o -> _state.update { it.copy(online = o) } } }
        watching = scope.launch {
            boardId.flatMapLatest { id -> if (id == null) flowOf(null) else source.board(id) }.collect { b ->
                labels = b?.labels?.map { QuickAddLabel(it.id, it.name) }
                reparse()
            }
        }
    }

    /** Applies a request to open: its board (else the last used, else a starred one) and text. */
    fun open(board: String?, list: String?, text: String?) {
        _state.update {
            it.copy(
                line = if (text != null) TextFieldValue(text, TextRange(text.length)) else it.line,
                error = null, added = null, sending = false, today = DueText.local(),
                listId = if (board != null) list else it.listId,
            )
        }
        reparse()
        scope.launch {
            if (source.boards.first() == null) {
                _state.update { it.copy(loadingBoards = true) }
                runCatching { source.refreshBoards() }
                _state.update { it.copy(loadingBoards = false) }
            }
            resolveBoard(board, list)
            if (source.people.first() == null) runCatching { source.refreshPeople() }
        }
    }

    private suspend fun resolveBoard(requested: String?, list: String? = null) {
        val boards = _state.value.boards
        if (boards.isEmpty()) return
        val id = requested?.takeIf { r -> boards.any { it.id == r } }
            ?: _state.value.boardId?.takeIf { requested == null && boards.any { b -> b.id == it } }
            ?: source.lastBoard()?.takeIf { l -> boards.any { it.id == l } }
            ?: boards.first().id
        setBoard(id, if (requested != null) list else _state.value.listId.takeIf { id == _state.value.boardId })
    }

    private fun setBoard(id: String, list: String?) {
        _state.update { s ->
            val lists = s.boards.firstOrNull { it.id == id }?.lists.orEmpty()
            s.copy(boardId = id, listId = list?.takeIf { l -> lists.any { it.id == l } })
        }
        if (boardId.value != id) {
            boardId.value = id
            scope.launch { runCatching { source.refreshBoard(id) } }
        }
    }

    /** Starred boards first (as Boards shows them), then the rest in order. */
    private fun ordered(boards: List<BoardsEntry>) = boards.filter { it.starred } + boards.filter { !it.starred }

    private fun reparse() {
        val s = _state.value
        val parsed = if (s.line.text.isBlank()) null else QuickAdd.parse(s.line.text, QuickAddContext(s.today, members, labels))
        _state.update { it.copy(parsed = parsed) }
    }

    fun onText(value: TextFieldValue) {
        val changed = value.text != _state.value.line.text
        _state.update { it.copy(line = value, error = if (changed) null else it.error, added = if (changed && value.text.isNotEmpty()) null else it.added) }
        if (changed) reparse()
    }

    fun onDescription(text: String) = _state.update { it.copy(description = text) }
    fun showDescription() = _state.update { it.copy(showDescription = true) }
    fun pickBoard(id: String) = setBoard(id, null)
    fun pickList(id: String?) = _state.update { it.copy(listId = id) }
    fun pickDue(due: QuickDue?) = _state.update { it.copy(due = due) }
    fun pickPriority(priority: QuickAddPriority?) = _state.update { it.copy(priority = priority) }
    fun setKeepAdding(on: Boolean) = _state.update { it.copy(keepAdding = on) }

    fun create(onOpen: (String) -> Unit = {}) {
        val s = _state.value
        val board = s.boardId ?: return
        if (s.sending) return
        val line = s.line.text.trim()
        if (line.isEmpty()) return
        val key = retry?.takeIf { it.first == line && it.second == board }?.third ?: newKey().also { retry = Triple(line, board, it) }
        _state.update { it.copy(sending = true, error = null) }
        scope.launch {
            val outcome = QuickAddCreator.create(
                line, board, s.listId, s.today, key,
                description = s.description.takeIf { it.isNotBlank() },
                due = s.due?.day(s.today),
                priority = s.priority,
                send = source::create,
            )
            when (outcome) {
                is QuickAddOutcome.Created -> {
                    val label = outcome.task.key.ifEmpty { outcome.task.title }
                    messages.show("Added $label" + (outcome.note?.let { ". $it" } ?: ""), "Open") { onOpen(outcome.task.id) }
                    finish(board, added = "Added $label")
                }
                QuickAddOutcome.Queued -> {
                    messages.show("Saved. It will be added when you're back online.")
                    finish(board, added = "Saved. It will be added when you're back online.")
                }
                is QuickAddOutcome.Failed -> {
                    _state.update { it.copy(sending = false, error = outcome.message) }
                    _events.trySend(QuickAddEvent.Failure)
                }
            }
        }
    }

    companion object {
        const val SAVED_LINE = "quickadd.line"
        const val SAVED_DESCRIPTION = "quickadd.description"
    }

    private suspend fun finish(board: String, added: String) {
        retry = null
        runCatching { source.setLastBoard(board) }
        val keep = _state.value.keepAdding
        _state.update {
            it.copy(
                sending = false, line = TextFieldValue(""), description = "", showDescription = false,
                due = null, priority = null, parsed = null, error = null, added = if (keep) added else null,
            )
        }
        _events.trySend(QuickAddEvent.Success)
        if (!keep) _events.trySend(QuickAddEvent.Close)
    }
}
