package app.taskeni.android.feature.task

import app.taskeni.android.data.ApiProvider
import app.taskeni.android.data.BoardRepository
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.CacheKeys
import app.taskeni.android.data.DemoApi
import app.taskeni.android.data.HomeRepository
import app.taskeni.android.data.InboxRepository
import app.taskeni.android.data.SnapshotCache
import app.taskeni.android.data.SyncOp
import app.taskeni.android.data.TaskPatch
import app.taskeni.android.data.TaskRepository
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.Person
import app.taskeni.android.model.Reminder
import app.taskeni.android.model.TaskActivity
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.model.TaskTimer
import app.taskeni.android.model.TimeLog
import app.taskeni.android.network.ApiException
import app.taskeni.android.session.Ids
import app.taskeni.android.session.SessionStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Everything the task page reads and writes, over the shared repositories. Property edits go
 * through [TaskRepository] (optimistic everywhere); the timer, time entries and estimate go over
 * Convex `sync:apply` like iOS `TimerStore` (docs/android/api-contract.md §3 Tasks).
 *
 * Demo mode keeps timers and time entries in memory here (the demo backend doesn't store them), so
 * the page behaves as it would against the server.
 */
@Singleton
class TaskPageRepository @Inject constructor(
    private val tasks: TaskRepository,
    private val boardRepo: BoardRepository,
    private val boardsRepo: BoardsRepository,
    private val homeRepo: HomeRepository,
    private val inbox: InboxRepository,
    private val apis: ApiProvider,
    private val session: SessionStore,
    private val cache: SnapshotCache,
) {
    /** Demo-only time state per task id. */
    data class DemoTime(val timer: TaskTimer? = null, val logs: List<TimeLog>? = null, val activity: List<TaskActivity> = emptyList())

    private val _demo = MutableStateFlow<Map<String, DemoTime>>(emptyMap())
    val demoTime: StateFlow<Map<String, DemoTime>> = _demo.asStateFlow()

    val isDemo: Boolean get() = session.state.value.demo

    /** The task, with demo-mode time state laid over it. */
    fun detail(taskId: String): Flow<TaskDetail?> = combine(tasks.detail(taskId), _demo) { d, demo ->
        if (d == null) null else demo[d.id]?.let { d.withDemo(it) } ?: d
    }

    fun board(boardId: String): Flow<BoardDetail?> = boardRepo.board(boardId)
    val people: Flow<List<Person>?> = boardsRepo.people
    val home: Flow<HomeData?> = homeRepo.home
    val reminders: Flow<List<Reminder>?> = inbox.page.map { it?.reminders }

    /** The signed-in person's id. */
    fun myId(home: HomeData?): String? = session.state.value.userId ?: home?.me?.id ?: if (isDemo) DemoApi.ME else null

    suspend fun refresh(taskId: String): TaskDetail = tasks.refresh(taskId)
    suspend fun refreshBoard(boardId: String) = boardRepo.refresh(boardId)
    suspend fun refreshPeople() = boardsRepo.refreshPeople()
    suspend fun refreshHome() = homeRepo.refresh()
    suspend fun refreshInbox() = inbox.refresh()

    // ---- Edits (TaskRepository: optimistic everywhere, queued offline) ----

    suspend fun update(taskId: String, patch: TaskPatch) = tasks.update(taskId, patch)
    suspend fun setDone(taskId: String, done: Boolean) = tasks.setDone(taskId, done)
    suspend fun addItem(taskId: String, text: String, checklistId: String?) = tasks.addChecklistItem(taskId, text, checklistId)
    suspend fun setItem(taskId: String, itemId: String, done: Boolean? = null, text: String? = null, remove: Boolean = false) =
        tasks.setChecklistItem(taskId, itemId, done, text, remove)
    suspend fun comment(taskId: String, body: String, me: Person?) = tasks.comment(taskId, body, me)
    suspend fun like(taskId: String, commentId: String, liked: Boolean) = tasks.likeComment(taskId, commentId, liked)
    suspend fun remind(taskId: String, atMillis: Long): Reminder = inbox.remind(taskId, atMillis)
    suspend fun cancelReminder(id: String) = inbox.cancelReminder(id)

    // ---- Time ----

    /**
     * Starts the timer on [d]. A timer running on another task ([running]: its id and start) stops
     * first and logs its time, in the same batch.
     */
    suspend fun startTimer(key: String, d: TaskDetail, me: String, running: Pair<String, Double>?, now: Long = System.currentTimeMillis()) {
        val timer = TaskTimer(me, now.toDouble())
        if (isDemo) {
            _demo.value.entries.firstOrNull { it.key != d.id && it.value.timer?.startedAt != null }?.let { (otherId, other) ->
                stopDemo(otherId, other, me, other.timer!!.startedAt!!, now)
            }
            _demo.update { it + (d.id to (it[d.id] ?: DemoTime(logs = d.timeLogs)).copy(timer = timer)) }
            return
        }
        val ops = mutableListOf<SyncOp>()
        if (running != null && running.first != d.id) {
            val other = apis.api.task(running.first)
            ops += TimeOps.stop(other.id, other.timeLogs, me, running.second, now)
        }
        ops += TimeOps.start(d.id, me, now)
        setCached(key) { it.copy(timer = timer) }
        try {
            apis.api.apply(ops)
        } catch (e: ApiException) {
            setCached(key) { it.copy(timer = d.timer) }
            throw e
        }
        refreshQuietly(key)
    }

    /** Stops the timer and logs the time. Returns the minutes logged. */
    suspend fun stopTimer(key: String, d: TaskDetail, me: String, now: Long = System.currentTimeMillis()): Int {
        val started = d.timer?.startedAt ?: return 0
        val minutes = TimeText.minutesSince(started, now)
        if (isDemo) {
            stopDemo(d.id, _demo.value[d.id] ?: DemoTime(logs = d.timeLogs), me, started, now)
            return minutes
        }
        val fresh = apis.api.task(d.id)
        setCached(key) { it.copy(timer = null) }
        try {
            apis.api.apply(TimeOps.stop(d.id, fresh.timeLogs, me, started, now))
        } catch (e: ApiException) {
            setCached(key) { it.copy(timer = d.timer) }
            throw e
        }
        refreshQuietly(key)
        return minutes
    }

    suspend fun logTime(key: String, d: TaskDetail, me: String, myName: String, minutes: Int, now: Long = System.currentTimeMillis()) {
        if (isDemo) {
            _demo.update { all ->
                val cur = all[d.id] ?: DemoTime(timer = d.timer, logs = d.timeLogs)
                all + (d.id to cur.copy(logs = listOf(TimeLog(Ids.make("tl"), me, myName, minutes, now.toDouble(), true)) + (cur.logs ?: d.timeLogs),
                    activity = cur.activity + TaskActivity(Ids.make("a"), myName, "logged " + TimeText.format(minutes), now.toDouble())))
            }
            return
        }
        val fresh = apis.api.task(d.id)
        apis.api.apply(TimeOps.log(d.id, fresh.timeLogs, me, minutes, now))
        refreshQuietly(key)
    }

    suspend fun removeLog(key: String, d: TaskDetail, entry: TimeLog) {
        if (isDemo) {
            _demo.update { all ->
                val cur = all[d.id] ?: DemoTime(timer = d.timer, logs = d.timeLogs)
                all + (d.id to cur.copy(logs = (cur.logs ?: d.timeLogs).filter { it.id != entry.id }))
            }
            return
        }
        setCached(key) { it.copy(timeLogs = it.timeLogs.filter { l -> l.id != entry.id }, trackedMinutes = (it.trackedMinutes - entry.minutes).coerceAtLeast(0)) }
        try {
            val fresh = apis.api.task(d.id)
            apis.api.apply(TimeOps.remove(d.id, fresh.timeLogs, entry.id))
        } finally {
            refreshQuietly(key)
        }
    }

    /** The estimate in minutes; null clears it. */
    suspend fun setEstimate(key: String, d: TaskDetail, minutes: Int?) {
        setCached(key) { it.copy(estimateMinutes = minutes) }
        try {
            // The demo backend stores the estimate itself, so it survives a refresh.
            apis.api.apply(TimeOps.estimate(d.id, minutes))
        } catch (e: ApiException) {
            setCached(key) { it.copy(estimateMinutes = d.estimateMinutes) }
            throw e
        }
        if (!isDemo) refreshQuietly(key)
    }

    private fun stopDemo(taskId: String, cur: DemoTime, me: String, startedAt: Double, now: Long) {
        val minutes = TimeText.minutesSince(startedAt, now)
        val name = session.state.value.userName ?: "Priya Shah"
        _demo.update { all ->
            val base = all[taskId] ?: cur
            all + (taskId to base.copy(
                timer = null,
                logs = listOf(TimeLog(Ids.make("tl"), me, name, minutes, now.toDouble(), true)) + (base.logs ?: cur.logs.orEmpty()),
                activity = base.activity + TaskActivity(Ids.make("a"), name, "logged " + TimeText.format(minutes), now.toDouble()),
            ))
        }
    }

    private suspend fun setCached(key: String, edit: (TaskDetail) -> TaskDetail) =
        cache.update(CacheKeys.task(key), TaskDetail.serializer(), edit)

    private suspend fun refreshQuietly(key: String) {
        runCatching { tasks.refresh(key) }
        runCatching { homeRepo.refresh() }
    }
}

/** Lays demo-mode time state over a task. */
internal fun TaskDetail.withDemo(t: TaskPageRepository.DemoTime): TaskDetail {
    val logs = t.logs ?: timeLogs
    return copy(
        timer = t.timer,
        timeLogs = logs,
        trackedMinutes = if (t.logs != null) logs.sumOf { it.minutes } else trackedMinutes,
        activity = activity + t.activity,
    )
}
