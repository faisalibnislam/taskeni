package app.taskeni.android.data

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import app.taskeni.android.data.TaskEdits.applying
import app.taskeni.android.data.TaskEdits.asPatch
import app.taskeni.android.data.TaskEdits.moving
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardsData
import app.taskeni.android.model.Checklist
import app.taskeni.android.model.ChecklistItem
import app.taskeni.android.model.FlagResult
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.MyHomeData
import app.taskeni.android.model.Person
import app.taskeni.android.model.PeopleData
import app.taskeni.android.model.Reminder
import app.taskeni.android.model.TaskComment
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.model.TasksData
import app.taskeni.android.network.ApiException
import app.taskeni.android.network.Wire
import app.taskeni.android.session.Ids
import app.taskeni.android.session.SessionStore
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.supervisorScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import javax.inject.Inject
import javax.inject.Singleton

/** The backend for the current session: sample data in demo mode, Taskeni otherwise. */
@Singleton
class ApiProvider @Inject constructor(private val session: SessionStore, private val remote: RemoteApi, private val demo: DemoApi) {
    val api: TaskeniApi get() = if (session.state.value.demo) demo else remote
}

/** Whether the device has a validated internet connection. */
@Singleton
class Connectivity @Inject constructor(@ApplicationContext context: Context) {
    private val cm = context.getSystemService(ConnectivityManager::class.java)
    private val _online = MutableStateFlow(isOnlineNow())
    val online: StateFlow<Boolean> = _online.asStateFlow()

    init {
        cm.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                _online.value = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
            }
            override fun onLost(network: Network) { _online.value = false }
        })
    }

    private fun isOnlineNow(): Boolean =
        cm.getNetworkCapabilities(cm.activeNetwork)?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
}

/** A short message for the snackbar host, optionally with an action (Undo). */
data class UserMessage(val text: String, val actionLabel: String? = null, val action: (suspend () -> Unit)? = null, val id: Long = System.nanoTime())

/** App-wide snackbar messages. Any repository or view model may post; the shell shows them. */
@Singleton
class UserMessages @Inject constructor() {
    private val _messages = MutableSharedFlow<UserMessage>(extraBufferCapacity = 8, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    val messages: SharedFlow<UserMessage> = _messages.asSharedFlow()
    fun show(text: String, actionLabel: String? = null, action: (suspend () -> Unit)? = null) {
        _messages.tryEmit(UserMessage(text, actionLabel, action))
    }
    fun error(e: Throwable) = show(e.userText())
}

fun Throwable.userText(): String = when (this) {
    is ApiException -> message ?: "Something went wrong. Try again."
    else -> "Something went wrong. Try again."
}

/** App scope for work that must outlive a screen (sends after a screen closes, refreshes). */
@Singleton
class AppScope @Inject constructor() : CoroutineScope by CoroutineScope(SupervisorJob() + Dispatchers.Default)

/** "Today" and the UTC offset, from the device's clock and zone. */
object Today {
    fun date(zone: ZoneId = ZoneId.systemDefault()): LocalDate = LocalDate.now(zone)
    fun offsetMinutes(zone: ZoneId = ZoneId.systemDefault()): Int = ZonedDateTime.now(zone).offset.totalSeconds / 60
}

// ---------------------------------------------------------------------------------------------
// Home and My work

@Singleton
class HomeRepository @Inject constructor(private val apis: ApiProvider, private val cache: SnapshotCache) {
    val home: Flow<HomeData?> = cache.observe(CacheKeys.HOME, HomeData.serializer())
    val myHome: Flow<MyHomeData?> = cache.observe(CacheKeys.MY_HOME, MyHomeData.serializer())

    suspend fun refresh() {
        cache.put(CacheKeys.HOME, HomeData.serializer(), apis.api.home())
    }

    suspend fun refreshMine() {
        cache.put(CacheKeys.MY_HOME, MyHomeData.serializer(), apis.api.myHome(Today.date(), Today.offsetMinutes()))
    }
}

// ---------------------------------------------------------------------------------------------
// Inbox

@Singleton
class InboxRepository @Inject constructor(private val apis: ApiProvider, private val cache: SnapshotCache) {
    val page: Flow<InboxPage?> = cache.observe(CacheKeys.INBOX, InboxPage.serializer())
    val unread: Flow<Int> = page.map { it?.unread ?: 0 }
    private val mutex = Mutex()

    /** Reloads what's loaded (at least the first page of 60, up to 200 rows). */
    suspend fun refresh() = mutex.withLock {
        val loaded = cache.get(CacheKeys.INBOX, InboxPage.serializer())?.items?.size ?: 0
        cache.put(CacheKeys.INBOX, InboxPage.serializer(), apis.api.inbox(loaded.coerceIn(60, 200), null))
    }

    /** Appends the next page. Returns false at the end. */
    suspend fun loadMore(): Boolean = mutex.withLock {
        val current = cache.get(CacheKeys.INBOX, InboxPage.serializer()) ?: return@withLock false
        val cursor = current.next ?: return@withLock false
        val next = apis.api.inbox(60, cursor)
        val seen = current.items.mapTo(HashSet()) { it.id }
        cache.put(CacheKeys.INBOX, InboxPage.serializer(), current.copy(
            items = current.items + next.items.filter { it.id !in seen },
            next = next.next,
            unread = next.unread,
        ))
        next.next != null
    }

    suspend fun setRead(ids: List<String>, read: Boolean): FlagResult {
        edit(ids) { it.copy(read = read) }
        return send { apis.api.setRead(ids, all = false, read = read) }
    }

    /** Marks everything read; the result's ids restore exactly those rows on Undo. */
    suspend fun markAllRead(): FlagResult {
        cache.update(CacheKeys.INBOX, InboxPage.serializer()) { p -> p.copy(items = p.items.map { it.copy(read = true) }, unread = 0) }
        return send { apis.api.setRead(null, all = true, read = true) }
    }

    suspend fun setArchived(ids: List<String>, archived: Boolean): FlagResult {
        edit(ids) { it.copy(archived = archived, read = if (archived) true else it.read) }
        return send { apis.api.setArchived(ids, all = false, archived = archived) }
    }

    suspend fun setBookmarked(ids: List<String>, bookmarked: Boolean): FlagResult {
        edit(ids) { it.copy(bookmarked = bookmarked) }
        return send { apis.api.setBookmarked(ids, bookmarked) }
    }

    suspend fun remind(taskId: String, atMillis: Long): Reminder {
        val r = apis.api.addReminder(taskId, atMillis)
        val reminder = Reminder(r.id, taskId, (r.at ?: atMillis.toDouble()))
        cache.update(CacheKeys.INBOX, InboxPage.serializer()) { p -> p.copy(reminders = p.reminders.filter { it.taskId != taskId } + reminder) }
        return reminder
    }

    suspend fun cancelReminder(id: String) {
        cache.update(CacheKeys.INBOX, InboxPage.serializer()) { p -> p.copy(reminders = p.reminders.filter { it.id != id }) }
        apis.api.deleteReminder(id)
    }

    private suspend fun edit(ids: List<String>, transform: (app.taskeni.android.model.InboxItem) -> app.taskeni.android.model.InboxItem) {
        val set = ids.toHashSet()
        cache.update(CacheKeys.INBOX, InboxPage.serializer()) { p ->
            val items = p.items.map { if (it.id in set) transform(it) else it }
            p.copy(items = items, unread = (p.unread - p.items.count { it.id in set && !it.read } + items.count { it.id in set && !it.read && !it.archived }).coerceAtLeast(0))
        }
    }

    private suspend fun send(block: suspend () -> FlagResult): FlagResult = try {
        block()
    } catch (e: ApiException) {
        runCatching { refresh() }
        throw e
    }
}

// ---------------------------------------------------------------------------------------------
// Boards and a board

@Singleton
class BoardsRepository @Inject constructor(private val apis: ApiProvider, private val cache: SnapshotCache) {
    val boards: Flow<BoardsData?> = cache.observe(CacheKeys.BOARDS, BoardsData.serializer())
    val people: Flow<List<Person>?> = cache.observe(CacheKeys.PEOPLE, PeopleData.serializer()).map { it?.people }

    suspend fun refresh() {
        cache.put(CacheKeys.BOARDS, BoardsData.serializer(), apis.api.boards())
    }

    suspend fun refreshPeople() {
        cache.put(CacheKeys.PEOPLE, PeopleData.serializer(), PeopleData(apis.api.people()))
    }

    /** Stars or unstars a board (Convex `stars/<boardId>`). Optimistic in Home and Boards. */
    suspend fun setStarred(boardId: String, starred: Boolean) {
        cache.update(CacheKeys.BOARDS, BoardsData.serializer()) { d -> d.copy(boards = d.boards.map { if (it.id == boardId) it.copy(starred = starred) else it }) }
        cache.update(CacheKeys.HOME, HomeData.serializer()) { d -> d.copy(boards = d.boards.map { if (it.id == boardId) it.copy(starred = starred) else it }) }
        try {
            apis.api.apply(listOf(SyncOp("stars", boardId, if (starred) mapOf("order" to System.currentTimeMillis().toDouble()) else null, delete = !starred)))
        } catch (e: ApiException) {
            runCatching { refresh() }
            throw e
        }
    }
}

@Singleton
class BoardRepository @Inject constructor(
    private val apis: ApiProvider,
    private val cache: SnapshotCache,
    private val tasks: TaskRepository,
) {
    fun board(id: String): Flow<BoardDetail?> = cache.observe(CacheKeys.board(id), BoardDetail.serializer())

    suspend fun refresh(id: String): BoardDetail {
        val detail = apis.api.board(id)
        cache.put(CacheKeys.board(id), BoardDetail.serializer(), detail)
        if (detail.id != id) cache.put(CacheKeys.board(detail.id), BoardDetail.serializer(), detail)
        cache.trim(CacheKeys.BOARD_PREFIX, keep = 8)
        return detail
    }

    /**
     * Keeps an open board current, as iOS does: every 20 s, backing off to 40 s and 60 s while nothing
     * changes, 60 s after a failure. Call from a screen's lifecycle-bound coroutine.
     */
    suspend fun poll(id: String) {
        var interval = 20_000L
        var last: BoardDetail? = null
        while (true) {
            delay(interval)
            interval = try {
                val next = refresh(id)
                if (next == last) (interval + 20_000L).coerceAtMost(60_000L) else 20_000L.also { last = next }
            } catch (e: ApiException) {
                60_000L
            }
        }
    }

    /** Moves a card to [index] in [listId] (drag and drop). Optimistic; reverts on failure. */
    suspend fun move(boardId: String, taskId: String, listId: String, index: Int?) {
        val key = CacheKeys.board(boardId)
        val before = cache.get(key, BoardDetail.serializer())
        val listName = before?.lists?.firstOrNull { it.id == listId }?.name
        cache.update(key, BoardDetail.serializer()) { it.moving(taskId, listId, index) }
        try {
            val summary = apis.api.moveTask(taskId, listId, index)
            tasks.applyEverywhere(taskId, summary.asPatch().copy(listName = listName ?: summary.list), boardsToo = false)
        } catch (e: ApiException) {
            if (before != null) cache.put(key, BoardDetail.serializer(), before)
            throw e
        }
    }

    suspend fun addList(boardId: String, name: String) {
        apis.api.addList(boardId, name)
        refresh(boardId)
    }

    suspend fun renameList(boardId: String, listId: String, name: String) {
        cache.update(CacheKeys.board(boardId), BoardDetail.serializer()) { b -> b.copy(lists = b.lists.map { if (it.id == listId) it.copy(name = name) else it }) }
        apis.api.renameList(listId, name)
    }
}

// ---------------------------------------------------------------------------------------------
// Tasks

/** A write kept for later (offline or failed), replayed by [SyncWorker]. */
@Serializable
sealed interface PendingOp {
    @Serializable data class Create(val task: NewTask, val clientKey: String) : PendingOp
    @Serializable data class Patch(val taskId: String, val fields: Map<String, kotlinx.serialization.json.JsonElement>) : PendingOp
    @Serializable data class Done(val taskId: String, val done: Boolean) : PendingOp
}

@Singleton
class TaskRepository @Inject constructor(
    private val apis: ApiProvider,
    private val cache: SnapshotCache,
    private val queue: OfflineQueue,
    private val scope: AppScope,
) {
    fun detail(id: String): Flow<TaskDetail?> = cache.observe(CacheKeys.task(id), TaskDetail.serializer())

    suspend fun refresh(id: String): TaskDetail {
        val detail = apis.api.task(id)
        cache.put(CacheKeys.task(id), TaskDetail.serializer(), detail)
        if (detail.id != id) cache.put(CacheKeys.task(detail.id), TaskDetail.serializer(), detail)
        cache.trim(CacheKeys.TASK_PREFIX, keep = 30)
        return detail
    }

    /**
     * Edits a task everywhere at once, then sends it. Offline (or a 5xx) the edit stays and is queued;
     * if the server refuses it, every copy goes back and the error is thrown.
     */
    suspend fun update(taskId: String, patch: TaskPatch) {
        if (patch.isEmpty) return
        val saved = snapshotAll(taskId)
        applyEverywhere(taskId, patch)
        try {
            val summary = apis.api.updateTask(taskId, patch)
            applyEverywhere(taskId, summary.asPatch().copy(listName = summary.list.ifEmpty { null }))
        } catch (e: ApiException) {
            if (e.retryable) {
                queue.add(if (patch.copy(done = null).isEmpty && patch.done != null) PendingOp.Done(taskId, patch.done) else PendingOp.Patch(taskId, patch.toJson()))
            } else {
                restore(saved)
                throw e
            }
        }
    }

    suspend fun setDone(taskId: String, done: Boolean) = update(taskId, TaskPatch(done = done))

    /**
     * Creates a task. A retry-safe client key lets the same task be re-sent after a timeout without
     * a duplicate; offline it is queued and added later.
     */
    suspend fun create(task: NewTask, clientKey: String = Ids.make("ck")): TaskSummary? = try {
        apis.api.createTask(task, clientKey).also { scope.launch { runCatching { refreshAround(it) } } }
    } catch (e: ApiException) {
        if (e.retryable) {
            queue.add(PendingOp.Create(task, clientKey))
            null
        } else throw e
    }

    suspend fun addChecklistItem(taskId: String, text: String, checklistId: String?) {
        val tempId = Ids.make("tmp")
        cache.update(CacheKeys.task(taskId), TaskDetail.serializer()) { d ->
            val lists = d.checklists.ifEmpty { listOf(Checklist(Ids.make("tmpcl"), "Checklist")) }
            val target = lists.firstOrNull { it.id == checklistId } ?: lists.first()
            d.copy(checklists = lists.map { if (it.id == target.id) it.copy(items = it.items + ChecklistItem(tempId, text)) else it })
        }
        try {
            apis.api.addChecklistItem(taskId, text, checklistId)
        } finally {
            runCatching { refresh(taskId) }
        }
    }

    suspend fun setChecklistItem(taskId: String, itemId: String, done: Boolean? = null, text: String? = null, remove: Boolean = false) {
        val key = CacheKeys.task(taskId)
        val before = cache.get(key, TaskDetail.serializer())
        cache.update(key, TaskDetail.serializer()) { d ->
            d.copy(checklists = d.checklists.map { c ->
                c.copy(items = c.items.mapNotNull { i ->
                    if (i.id != itemId) i else if (remove) null else i.copy(done = done ?: i.done, text = text ?: i.text)
                })
            })
        }
        try {
            apis.api.setChecklistItem(taskId, itemId, done, text, remove)
        } catch (e: ApiException) {
            if (before != null) cache.put(key, TaskDetail.serializer(), before)
            throw e
        }
    }

    suspend fun comment(taskId: String, body: String, me: Person?) {
        val key = CacheKeys.task(taskId)
        val pending = TaskComment(Ids.make("tmp"), me ?: Person("me", "You"), body, System.currentTimeMillis().toDouble(), mine = true)
        cache.update(key, TaskDetail.serializer()) { it.copy(comments = it.comments + pending) }
        try {
            apis.api.addComment(taskId, body)
        } catch (e: ApiException) {
            cache.update(key, TaskDetail.serializer()) { d -> d.copy(comments = d.comments.filter { it.id != pending.id }) }
            throw e
        } finally {
            runCatching { refresh(taskId) }
        }
    }

    suspend fun likeComment(taskId: String, commentId: String, liked: Boolean) {
        val key = CacheKeys.task(taskId)
        cache.update(key, TaskDetail.serializer()) { d ->
            d.copy(comments = d.comments.map { if (it.id == commentId) it.copy(liked = liked, likes = (it.likes + if (liked) 1 else -1).coerceAtLeast(0)) else it })
        }
        val (isLiked, likes) = apis.api.likeComment(commentId, liked)
        cache.update(key, TaskDetail.serializer()) { d -> d.copy(comments = d.comments.map { if (it.id == commentId) it.copy(liked = isLiked, likes = likes) else it }) }
    }

    /** Writes [patch] into every cached copy of the task. */
    suspend fun applyEverywhere(taskId: String, patch: TaskPatch, boardsToo: Boolean = true) {
        cache.update(CacheKeys.HOME, HomeData.serializer()) { it.applying(taskId, patch) }
        cache.update(CacheKeys.MY_HOME, MyHomeData.serializer()) { it.applying(taskId, patch) }
        cache.update(CacheKeys.INBOX, InboxPage.serializer()) { it.applying(taskId, patch) }
        cache.update(CacheKeys.MY_TASKS, TasksData.serializer()) { d -> d.copy(tasks = d.tasks.map { if (it.id == taskId || it.key == taskId) it.applying(patch) else it }) }
        cache.update(CacheKeys.task(taskId), TaskDetail.serializer()) { it.applying(patch) }
        if (boardsToo) for (key in cache.keys(CacheKeys.BOARD_PREFIX)) {
            cache.update(key, BoardDetail.serializer()) { it.applying(taskId, patch) }
        }
    }

    private suspend fun refreshAround(task: TaskSummary) = supervisorScope {
        launch { runCatching { cache.put(CacheKeys.HOME, HomeData.serializer(), apis.api.home()) } }
        if (cache.get(CacheKeys.board(task.boardId), BoardDetail.serializer()) != null) {
            launch { runCatching { cache.put(CacheKeys.board(task.boardId), BoardDetail.serializer(), apis.api.board(task.boardId)) } }
        }
    }

    private suspend fun snapshotAll(taskId: String): Map<String, String> {
        val keys = listOf(CacheKeys.HOME, CacheKeys.MY_HOME, CacheKeys.INBOX, CacheKeys.MY_TASKS, CacheKeys.task(taskId)) + cache.keys(CacheKeys.BOARD_PREFIX)
        return keys.mapNotNull { k -> cache.raw(k)?.let { k to it } }.toMap()
    }

    private suspend fun restore(saved: Map<String, String>) {
        saved.forEach { (k, v) -> cache.putRaw(k, v) }
    }
}

/** Raw access for whole-snapshot rollback. */
suspend fun SnapshotCache.raw(key: String): String? = get(key, kotlinx.serialization.json.JsonElement.serializer())?.toString()
suspend fun SnapshotCache.putRaw(key: String, json: String) =
    put(key, kotlinx.serialization.json.JsonElement.serializer(), Wire.store.parseToJsonElement(json))

@Singleton
class SearchRepository @Inject constructor(private val apis: ApiProvider) {
    suspend fun search(query: String): List<TaskSummary> = if (query.isBlank()) emptyList() else apis.api.search(query.trim(), 40)
}

@Singleton
class MyTasksRepository @Inject constructor(private val apis: ApiProvider, private val cache: SnapshotCache) {
    val tasks: Flow<TasksData?> = cache.observe(CacheKeys.MY_TASKS, TasksData.serializer())
    suspend fun refresh() {
        cache.put(CacheKeys.MY_TASKS, TasksData.serializer(), apis.api.myTasks(null, includeDone = false))
    }
}

// ---------------------------------------------------------------------------------------------
// Offline queue

@Singleton
class OfflineQueue @Inject constructor(
    private val dao: PendingOpDao,
    private val session: SessionStore,
    private val scheduler: SyncScheduler,
) {
    private val json = Wire.store
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    val pending: Flow<List<PendingOpEntity>> = session.state.map { it.accountKey }.distinctUntilChanged().flatMapLatest { dao.observe(it) }

    suspend fun add(op: PendingOp) {
        dao.put(PendingOpEntity(
            id = Ids.make("op"),
            account = session.state.value.accountKey,
            kind = op::class.simpleName ?: "op",
            payload = json.encodeToString(PendingOp.serializer(), op),
            createdAt = System.currentTimeMillis(),
        ))
        scheduler.schedule()
    }

    /** Sends queued writes in order. Stops at the first connectivity problem; keeps refused ones as failed. */
    suspend fun flush(api: TaskeniApi): Boolean {
        for (entity in dao.pending(session.state.value.accountKey)) {
            val op = runCatching { json.decodeFromString(PendingOp.serializer(), entity.payload) }.getOrNull()
            if (op == null) { dao.delete(entity.id); continue }
            try {
                when (op) {
                    is PendingOp.Create -> api.createTask(op.task, op.clientKey)
                    is PendingOp.Done -> api.updateTask(op.taskId, TaskPatch(done = op.done))
                    is PendingOp.Patch -> api.updateTaskRaw(op.taskId, op.fields)
                }
                dao.delete(entity.id)
            } catch (e: ApiException) {
                if (e.retryable || e is ApiException.SignedOut) {
                    dao.put(entity.copy(attempts = entity.attempts + 1))
                    return false
                }
                dao.put(entity.copy(attempts = entity.attempts + 1, failure = e.userText()))
            }
        }
        return true
    }
}

/** For replaying a stored patch body as-is. */
suspend fun TaskeniApi.updateTaskRaw(taskId: String, fields: Map<String, kotlinx.serialization.json.JsonElement>) {
    if (this is RemoteApi) updateTaskJson(taskId, kotlinx.serialization.json.JsonObject(fields)) else Unit
}

@Suppress("unused")
private val stringSer = String.serializer()
