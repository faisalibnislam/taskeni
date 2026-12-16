package app.taskeni.android.feature.task

import androidx.compose.runtime.Immutable
import androidx.compose.runtime.Stable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.Change
import app.taskeni.android.data.TaskPatch
import app.taskeni.android.data.UserMessages
import app.taskeni.android.data.userText
import app.taskeni.android.domain.DueText
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardList
import app.taskeni.android.model.ChecklistItem
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.Person
import app.taskeni.android.model.Reminder
import app.taskeni.android.model.TaskComment
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.model.TimeLog
import app.taskeni.android.network.ApiException
import dagger.assisted.Assisted
import dagger.assisted.AssistedFactory
import dagger.assisted.AssistedInject
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** Why the page couldn't show the task (only when nothing is cached). */
@Immutable
data class TaskLoadError(val notFound: Boolean, val message: String)

/** One time entry as the page shows it. */
@Immutable
data class TimeEntryRow(val log: TimeLog, val text: String)

@Immutable
data class TaskUiState(
    val taskId: String,
    val today: String,
    val detail: TaskDetail? = null,
    val refreshing: Boolean = false,
    val error: TaskLoadError? = null,
    /** The last refresh failed for lack of a connection: the page shows the saved copy. */
    val stale: Boolean = false,
    val lists: List<BoardList> = emptyList(),
    val completionListId: String? = null,
    val labels: List<LabelTag> = emptyList(),
    /** Who can be assigned: the board's people, else the workspace's. */
    val people: List<Person> = emptyList(),
    val boardIcon: String? = null,
    val boardColorHex: String? = null,
    val myId: String? = null,
    val reminder: Reminder? = null,
    val timerBusy: Boolean = false,
    /** When my timer runs here, its start (epoch ms). */
    val myTimerStartedAt: Double? = null,
    /** "Marco is tracking time" when someone else's timer runs here. */
    val otherTracker: String? = null,
    /** Newest first, as iOS. */
    val entries: List<TimeEntryRow> = emptyList(),
    val checklistDone: Int = 0,
    val checklistTotal: Int = 0,
) {
    val canEdit: Boolean get() = detail?.canEdit ?: false
    val loading: Boolean get() = detail == null && error == null
}

/** What the task page can ask for. The view model implements it; previews and tests pass [Preview]. */
@Stable
interface TaskActions {
    fun refresh() {}
    fun setTitle(title: String) {}
    fun setDone(done: Boolean) {}
    fun moveTo(list: BoardList) {}
    fun setPriority(priority: String) {}
    fun setDue(date: String?, time: String?) {}
    fun setStart(date: String?) {}
    fun setAssignees(ids: Set<String>) {}
    fun setLabels(ids: Set<String>) {}
    fun setDescription(text: String) {}
    fun toggleItem(item: ChecklistItem) {}
    fun renameItem(item: ChecklistItem, text: String) {}
    fun deleteItem(item: ChecklistItem) {}
    fun addItem(text: String, checklistId: String?) {}
    /** Sends a comment; [onFailed] gets the text back to put in the composer again. */
    fun sendComment(body: String, onFailed: (String) -> Unit) {}
    fun like(comment: TaskComment) {}
    fun toggleTimer() {}
    fun logTime(text: String): Boolean = true
    fun setEstimate(text: String) {}
    fun removeEntry(log: TimeLog) {}
    fun remind(atMillis: Long) {}
    fun cancelReminder() {}
    fun copied() {}
    /** A short message in the snackbar. */
    fun notice(text: String) {}

    object Preview : TaskActions
}

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel(assistedFactory = TaskViewModel.Factory::class)
class TaskViewModel @AssistedInject constructor(
    @Assisted private val taskId: String,
    private val repo: TaskPageRepository,
    private val messages: UserMessages,
) : ViewModel(), TaskActions {

    @AssistedFactory
    interface Factory {
        fun create(taskId: String): TaskViewModel
    }

    private data class Local(
        val refreshing: Boolean = false,
        val error: TaskLoadError? = null,
        val stale: Boolean = false,
        val timerBusy: Boolean = false,
    )

    private val local = MutableStateFlow(Local())

    private val detail = repo.detail(taskId)
    private val board = detail.map { it?.boardId }.distinctUntilChanged().flatMapLatest { id ->
        if (id.isNullOrEmpty()) flowOf(null) else repo.board(id)
    }

    val state: StateFlow<TaskUiState> = combine(detail, board, repo.people, repo.home, repo.reminders, local) { values ->
        @Suppress("UNCHECKED_CAST")
        build(values[0] as TaskDetail?, values[1] as BoardDetail?, values[2] as List<Person>?, values[3] as HomeData?, values[4] as List<Reminder>?, values[5] as Local)
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), TaskUiState(taskId, DueText.local()))

    init {
        refresh()
    }

    private fun build(d: TaskDetail?, b: BoardDetail?, people: List<Person>?, home: HomeData?, reminders: List<Reminder>?, l: Local): TaskUiState {
        val me = repo.myId(home)
        val timer = d?.timer
        val mine = timer?.startedAt != null && timer.userId == me
        val other = if (timer?.startedAt != null && !mine) {
            d.people.firstOrNull { it.id == timer.userId }?.name?.substringBefore(' ')
                ?: (b?.people ?: people)?.firstOrNull { it.id == timer.userId }?.name?.substringBefore(' ')
                ?: "Someone"
        } else null
        val items = d?.checklists?.flatMap { it.items }.orEmpty()
        return TaskUiState(
            taskId = taskId,
            today = home?.today ?: DueText.local(),
            detail = d,
            refreshing = l.refreshing,
            error = if (d == null) l.error else null,
            stale = l.stale && d != null,
            lists = b?.lists.orEmpty(),
            completionListId = b?.completionListId,
            labels = b?.labels.orEmpty(),
            people = b?.people?.takeIf { it.isNotEmpty() } ?: people.orEmpty(),
            boardIcon = b?.icon,
            boardColorHex = b?.colorHex,
            myId = me,
            reminder = d?.let { t -> reminders?.firstOrNull { it.taskId == t.id || it.taskId == taskId } },
            timerBusy = l.timerBusy,
            myTimerStartedAt = if (mine) timer.startedAt else null,
            otherTracker = other,
            entries = d?.timeLogs.orEmpty().sortedByDescending { it.at }.map { TimeEntryRow(it, TimeText.format(it.minutes)) },
            checklistDone = items.count { it.done },
            checklistTotal = items.size,
        )
    }

    // ---- Loading ----

    override fun refresh() {
        viewModelScope.launch {
            local.update { it.copy(refreshing = true) }
            try {
                val d = repo.refresh(taskId)
                local.update { it.copy(refreshing = false, error = null, stale = false) }
                launch { runCatching { repo.refreshBoard(d.boardId) } }
                launch { if (repo.people.first().isNullOrEmpty()) runCatching { repo.refreshPeople() } }
                launch { if (repo.reminders.first() == null) runCatching { repo.refreshInbox() } }
                launch { if (repo.home.first() == null) runCatching { repo.refreshHome() } }
            } catch (e: ApiException) {
                local.update {
                    it.copy(
                        refreshing = false,
                        stale = e.retryable,
                        error = when (e) {
                            is ApiException.NotFound -> TaskLoadError(true, "It may have been deleted, or you no longer have access to it.")
                            is ApiException.Forbidden -> TaskLoadError(true, e.userText())
                            else -> TaskLoadError(false, e.userText())
                        },
                    )
                }
            }
        }
    }

    // ---- Properties ----

    private val current: TaskDetail? get() = state.value.detail

    private fun edit(patch: TaskPatch, success: String? = null) {
        viewModelScope.launch {
            try {
                repo.update(taskId, patch)
                success?.let { messages.show(it) }
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    override fun setTitle(title: String) {
        val d = current ?: return
        val t = title.trim()
        if (t.isEmpty() || t == d.title) return
        edit(TaskPatch(title = t))
    }

    override fun setDone(done: Boolean) {
        val d = current ?: return
        viewModelScope.launch {
            try {
                repo.setDone(taskId, done)
                messages.show(if (done) "Completed ${d.key}" else "Reopened ${d.key}", "Undo") { repo.setDone(taskId, !done) }
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    override fun moveTo(list: BoardList) {
        val d = current ?: return
        if (list.id == d.listId) return
        edit(TaskPatch(listId = list.id, listName = list.name), "Moved to ${list.name}")
    }

    override fun setPriority(priority: String) {
        if (priority == current?.priority) return
        edit(TaskPatch(priority = priority))
    }

    override fun setDue(date: String?, time: String?) {
        val d = current ?: return
        // A time with no date means today, as iOS.
        val day = date ?: if (time != null) state.value.today else null
        if (day == d.dueDate && time == d.dueTime) return
        edit(TaskPatch(dueDate = Change(day), dueTime = Change(if (day == null) null else time)))
    }

    override fun setStart(date: String?) {
        if (date == current?.startDate) return
        edit(TaskPatch(startDate = Change(date)))
    }

    override fun setAssignees(ids: Set<String>) {
        val s = state.value
        val d = s.detail ?: return
        val known = (s.people + d.people).distinctBy { it.id }
        val picked = ids.mapNotNull { id -> known.firstOrNull { it.id == id } }
            .sortedBy { p -> s.people.indexOfFirst { it.id == p.id }.let { if (it < 0) Int.MAX_VALUE else it } }
        if (picked.map { it.id }.toSet() == d.people.map { it.id }.toSet()) return
        edit(TaskPatch(assignees = picked))
    }

    override fun setLabels(ids: Set<String>) {
        val s = state.value
        val d = s.detail ?: return
        val known = (s.labels + d.labelTags).distinctBy { it.id.ifEmpty { it.name } }
        val picked = known.filter { (it.id.ifEmpty { it.name }) in ids }
        if (picked.map { it.name }.toSet() == d.labelTags.map { it.name }.toSet()) return
        edit(TaskPatch(labels = picked))
    }

    override fun setDescription(text: String) {
        if (text == current?.description) return
        edit(TaskPatch(description = text))
    }

    // ---- Checklists ----

    override fun toggleItem(item: ChecklistItem) {
        viewModelScope.launch {
            try { repo.setItem(taskId, item.id, done = !item.done) } catch (e: ApiException) { messages.error(e) }
        }
    }

    override fun renameItem(item: ChecklistItem, text: String) {
        val t = text.trim()
        if (t.isEmpty() || t == item.text) return
        viewModelScope.launch {
            try { repo.setItem(taskId, item.id, text = t) } catch (e: ApiException) { messages.error(e) }
        }
    }

    override fun deleteItem(item: ChecklistItem) {
        val checklistId = current?.checklists?.firstOrNull { c -> c.items.any { it.id == item.id } }?.id
        viewModelScope.launch {
            try {
                repo.setItem(taskId, item.id, remove = true)
                messages.show("Item deleted", "Undo") { repo.addItem(taskId, item.text, checklistId) }
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    override fun addItem(text: String, checklistId: String?) {
        val t = text.trim()
        if (t.isEmpty()) return
        viewModelScope.launch {
            try { repo.addItem(taskId, t, checklistId) } catch (e: ApiException) { messages.show("Couldn't add the item. ${e.userText()}") }
        }
    }

    // ---- Comments ----

    override fun sendComment(body: String, onFailed: (String) -> Unit) {
        val t = body.trim()
        if (t.isEmpty()) return
        viewModelScope.launch {
            val me = repo.home.first()?.me
            try {
                repo.comment(taskId, t, me)
            } catch (e: ApiException) {
                onFailed(body)
                messages.show("Couldn't send your comment. ${e.userText()}")
            }
        }
    }

    override fun like(comment: TaskComment) {
        viewModelScope.launch {
            try { repo.like(taskId, comment.id, !comment.liked) } catch (e: ApiException) { messages.error(e) }
        }
    }

    // ---- Time ----

    override fun toggleTimer() {
        val s = state.value
        val d = s.detail ?: return
        if (s.timerBusy) return
        val me = s.myId ?: return messages.show("Sign in to continue.")
        local.update { it.copy(timerBusy = true) }
        viewModelScope.launch {
            try {
                if (s.myTimerStartedAt != null) {
                    val m = repo.stopTimer(taskId, d, me)
                    messages.show("${TimeText.format(m)} logged")
                } else {
                    val running = repo.home.first()?.runningTimer?.let { it.id to it.startedAt }
                    repo.startTimer(taskId, d, me, running)
                }
            } catch (e: ApiException) {
                messages.error(e)
            } finally {
                local.update { it.copy(timerBusy = false) }
            }
        }
    }

    /** False (and a message) when [text] isn't a duration. */
    override fun logTime(text: String): Boolean {
        val s = state.value
        val d = s.detail ?: return false
        val minutes = TimeText.parse(text)
        if (minutes <= 0) {
            messages.show("Enter a duration such as 45m or 1h 30m")
            return false
        }
        val me = s.myId ?: return false
        viewModelScope.launch {
            try {
                val name = repo.home.first()?.me?.name ?: "You"
                repo.logTime(taskId, d, me, name, minutes)
                messages.show("${TimeText.format(minutes)} logged")
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
        return true
    }

    override fun setEstimate(text: String) {
        val d = current ?: return
        val minutes = TimeText.parse(text).takeIf { it > 0 }
        if (minutes == d.estimateMinutes) return
        viewModelScope.launch {
            try { repo.setEstimate(taskId, d, minutes) } catch (e: ApiException) { messages.error(e) }
        }
    }

    override fun removeEntry(log: TimeLog) {
        val d = current ?: return
        viewModelScope.launch {
            try { repo.removeLog(taskId, d, log) } catch (e: ApiException) { messages.error(e) }
        }
    }

    // ---- Reminder ----

    override fun remind(atMillis: Long) {
        val d = current ?: return
        if (atMillis <= System.currentTimeMillis()) return messages.show("Pick a time in the future.")
        viewModelScope.launch {
            try {
                repo.remind(d.id, atMillis)
                messages.show("Reminder set for ${ReminderText.at(atMillis)}")
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    override fun cancelReminder() {
        val r = state.value.reminder ?: return
        viewModelScope.launch {
            try {
                repo.cancelReminder(r.id)
                messages.show("Reminder cancelled")
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }

    override fun copied() = messages.show("Link copied")

    override fun notice(text: String) = messages.show(text)
}
