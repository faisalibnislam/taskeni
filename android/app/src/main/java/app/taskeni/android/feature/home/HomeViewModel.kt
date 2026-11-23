package app.taskeni.android.feature.home

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.AppRefresher
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.HomeRepository
import app.taskeni.android.data.InboxRepository
import app.taskeni.android.data.UserMessages
import app.taskeni.android.data.userText
import app.taskeni.android.domain.DueText
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.InboxPage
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
import java.time.LocalTime
import java.util.Locale
import javax.inject.Inject

// ---- What Home shows (derived in the view model, so composition only draws) ----

@Immutable
data class WeekBar(val iso: String, val label: String, val dayOfMonth: String, val count: Int, val today: Boolean, val weekend: Boolean, val title: String)

@Immutable
data class LineRow(val id: String, val ref: String, val title: String, val detail: String, val danger: Boolean = false, val people: List<Person> = emptyList())

@Immutable
data class DoneUi(val count: Int, val note: String, val weeks: List<Int>, val rows: List<LineRow>, val total: Int)

@Immutable
data class TimeDayUi(val label: String, val value: String, val minutes: Int, val today: Boolean, val spoken: String)

@Immutable
data class TimeBoardUi(val id: String, val name: String, val icon: String?, val colorHex: String?, val minutes: Int, val label: String, val share: Float)

@Immutable
data class TimeUi(
    val note: String,
    val days: List<TimeDayUi>,
    val peak: Int,
    val boards: List<TimeBoardUi>,
    /** Tasks finished in 30 days with an estimate; 0 hides the comparison. */
    val estN: Int,
    val logged: String,
    val estimated: String,
    val percent: Int,
    val over: Boolean,
)

@Immutable
data class BoardUi(val id: String, val name: String, val icon: String?, val colorHex: String?, val health: HomeFormat.Health, val detail: String, val overdue: Boolean)

@Immutable
data class FollowUi(val id: String, val who: Person?, val line: String, val detail: String, val ref: String?)

@Immutable
data class MineUi(
    val week: List<WeekBar>,
    val weekPeak: Int,
    val overdue: Int,
    val blocking: List<LineRow>,
    val review: List<LineRow>,
    val done: DoneUi,
    val time: TimeUi,
    val boards: List<BoardUi>,
    val following: List<FollowUi>,
)

@Immutable
data class TaskSetUi(val source: TaskSetSource, val title: String, val summary: String, val tasks: List<WorkTask>, val boards: Int)

@Immutable
data class HomeUiState(
    /** False until Home's first answer is on the device. */
    val loaded: Boolean = false,
    /** Shown instead of the cards when nothing could be loaded. */
    val error: String? = null,
    val refreshing: Boolean = false,
    val today: String = LocalDate.now().toString(),
    val subtitle: String? = null,
    val glance: GlanceNumbers? = null,
    val yourTasks: Map<YourTasksTab, List<WorkTask>> = emptyMap(),
    val inbox: InboxDigest = InboxDigest(false, emptyList(), 0, 0),
    val mine: MineUi? = null,
    val taskSet: TaskSetUi? = null,
)

private data class Flags(
    val refreshing: Boolean = false,
    val error: String? = null,
    val openSet: TaskSetSource? = null,
    /** Done toggles on Done lately's list, which the cache doesn't carry. */
    val doneOverrides: Map<String, Boolean> = emptyMap(),
)

@HiltViewModel
class HomeViewModel @Inject constructor(
    private val home: HomeRepository,
    private val inbox: InboxRepository,
    private val boards: BoardsRepository,
    private val refresher: AppRefresher,
    private val actions: TaskQuickActions,
    private val messages: UserMessages,
) : ViewModel() {
    private val flags = MutableStateFlow(Flags())

    val state: StateFlow<HomeUiState> = combine(home.home, home.myHome, inbox.page, boards.people, flags) { h, m, page, people, f ->
        HomeBuilder.build(h, m, page, people.orEmpty(), f.refreshing, f.error, f.openSet, f.doneOverrides)
    }
        .flowOn(Dispatchers.Default)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), HomeUiState())

    init {
        viewModelScope.launch { load() }
    }

    /** First load: Home and My work together; people and the Inbox when they aren't on the device yet. */
    private suspend fun load() {
        try {
            coroutineScope {
                listOf(async { home.refresh() }, async { home.refreshMine() }).awaitAll()
            }
            flags.update { it.copy(error = null) }
        } catch (e: ApiException.SignedOut) {
            refresher.refreshNow { throw e }
        } catch (e: ApiException) {
            if (home.home.first() == null) flags.update { it.copy(error = e.userText()) }
        }
        if (boards.people.first() == null) runCatching { boards.refreshPeople() }
        if (inbox.page.first() == null) runCatching { inbox.refresh() }
    }

    fun retry() {
        flags.update { it.copy(error = null) }
        viewModelScope.launch { load() }
    }

    /** Pull to refresh. */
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

    fun setDone(task: WorkTask, done: Boolean) {
        flags.update { it.copy(doneOverrides = it.doneOverrides + (task.id to done)) }
        viewModelScope.launch {
            actions.setDone(task.id, done)
            refreshQuietly()
        }
    }

    fun reschedule(task: WorkTask, to: String?) {
        val today = state.value.today
        viewModelScope.launch {
            actions.reschedule(task.id, task.row.dueDate, task.row.dueTime, to, today)
            refreshQuietly()
        }
    }

    fun setPriority(task: WorkTask, priority: String) {
        viewModelScope.launch { actions.setPriority(task.id, priority) }
    }

    fun link(task: WorkTask): String = actions.link(task.boardId, task.ref)
    fun linkCopied() = actions.linkCopied()

    /** Opening an Inbox group marks its unread rows read. */
    fun markRead(group: InboxGroup) {
        if (group.unreadIds.isEmpty()) return
        viewModelScope.launch {
            try { inbox.setRead(group.unreadIds, true) } catch (e: ApiException) { messages.error(e) }
        }
    }

    fun openSet(source: TaskSetSource?) = flags.update { it.copy(openSet = source) }

    /** After an edit, Home's lists and counts catch up (as iOS refreshes Home after each change). */
    private suspend fun refreshQuietly() {
        runCatching {
            coroutineScope { listOf(async { home.refresh() }, async { home.refreshMine() }).awaitAll() }
        }
    }
}

/** Builds [HomeUiState] from the cached answers. Pure, so it's tested without a device. */
object HomeBuilder {
    fun build(
        h: HomeData?,
        m: MyHomeData?,
        page: InboxPage?,
        people: List<Person>,
        refreshing: Boolean = false,
        error: String? = null,
        openSet: TaskSetSource? = null,
        overrides: Map<String, Boolean> = emptyMap(),
        now: Long = System.currentTimeMillis(),
        localDay: String = localToday(),
        hour: Int = LocalTime.now().hour,
        locale: Locale = Locale.getDefault(),
    ): HomeUiState {
        val today = h?.today ?: localDay
        val me = h?.me
        val byId = (people + listOfNotNull(me)).associateBy { it.id }
        val mine = if (h != null && m != null) mine(m, today, byId, me?.id, now, localDay, locale) else null
        return HomeUiState(
            loaded = h != null,
            error = if (h == null) error else null,
            refreshing = refreshing,
            today = today,
            subtitle = h?.let { "${HomeFormat.greeting(hour, me?.name)} · ${HomeFormat.longDate(today, locale)}" },
            glance = h?.let { GlanceNumbers.of(it.counts) },
            yourTasks = h?.let { home -> YourTasksTab.entries.associateWith { tab -> tab.of(home).map { it.toWork(byId, me?.id) } } }.orEmpty(),
            inbox = HomeInbox.digest(page, now),
            mine = mine,
            taskSet = openSet?.let { taskSet(it, h, m, byId, me?.id, today, overrides) },
        )
    }

    private fun mine(m: MyHomeData, today: String, people: Map<String, Person>, me: String?, now: Long, localDay: String, locale: Locale): MineUi {
        val first = { id: String -> HomeFormat.firstName(people[id]?.name).ifEmpty { null } }
        val week = m.week.map { d ->
            val diff = DueText.days(today, d.iso) ?: 0
            WeekBar(
                iso = d.iso,
                label = if (diff == 0) "Today" else HomeFormat.weekday(d.iso, locale),
                dayOfMonth = HomeFormat.dayOfMonth(d.iso),
                count = d.tasks.count { !it.done },
                today = diff == 0,
                weekend = d.weekend,
                title = HomeFormat.dayTitle(d.iso, today, locale),
            )
        }
        val blocking = m.blocking.map { b ->
            val keys = HomeFormat.joinAnd(b.waiting.map { it.key.ifEmpty { it.title } })
            val waitingIds = b.waiting.flatMap { it.assigneeIds }.distinct().filter { it != me }.sorted()
            val names = waitingIds.mapNotNull(first)
            LineRow(
                id = b.task.id, ref = b.task.key.ifEmpty { b.task.id }, title = b.task.title,
                detail = if (names.isEmpty()) "Holding up $keys" else "Holding up $keys for ${HomeFormat.joinAnd(names)}",
                danger = (b.task.dueDate?.let { DueText.days(today, it) } ?: 0) < 0,
                people = waitingIds.mapNotNull { people[it] },
            )
        }
        val review = m.review.map { t ->
            LineRow(t.id, t.key.ifEmpty { t.id }, t.title, listOfNotNull(t.list.ifEmpty { null }, t.board.ifEmpty { null }, t.updatedAt?.let { "moved ${RelTime.text(it, now)}" }).joinToString(" · "))
        }
        val d = m.done
        val usual = d.usual
        val usualText = usual?.let { if (it == Math.floor(it)) it.toInt().toString() else String.format(locale, "%.1f", it) }
        val doneNote = when {
            usual == null -> "Last 7 days"
            d.count > usual -> "Last 7 days · above usual ($usualText)"
            d.count < usual -> "Last 7 days · below usual ($usualText)"
            else -> "Last 7 days · about usual"
        }
        val done = DoneUi(
            count = d.count, note = doneNote, weeks = d.weeks.map { it.n },
            rows = d.tasks.take(4).map { t -> LineRow(t.id, t.key.ifEmpty { t.id }, t.title, listOfNotNull(t.board.ifEmpty { null }, t.completedAt?.let { "done ${RelTime.text(it, now)}" }).joinToString(" · ")) },
            total = d.tasks.size,
        )
        val tm = m.time
        val ratio = tm.logged.toDouble() / tm.est.coerceAtLeast(1)
        val time = TimeUi(
            note = if (tm.total > 0) "${HomeFormat.minutes(tm.total)} since Monday" else "None since Monday",
            days = tm.days.map { day ->
                val isToday = day.iso == localDay
                val name = HomeFormat.weekday(day.iso, locale)
                TimeDayUi(if (isToday) "Today" else name, if (day.min > 0) HomeFormat.minutes(day.min) else "", day.min, isToday, "$name: ${HomeFormat.minutes(day.min)}")
            },
            peak = maxOf(60, tm.days.maxOfOrNull { it.min } ?: 0),
            boards = tm.boards.take(4).map { b ->
                TimeBoardUi(b.id, b.name, b.icon, b.colorHex, b.min, HomeFormat.minutes(b.min), (b.min.toFloat() / tm.total.coerceAtLeast(1)).coerceIn(0f, 1f))
            },
            estN = tm.estN, logged = HomeFormat.minutes(tm.logged), estimated = HomeFormat.minutes(tm.est),
            percent = (ratio * 100).toInt(), over = ratio > 1.25,
        )
        val boards = m.boards.map { b ->
            val all = "${b.open} open in all"
            val detail = when {
                b.mineOpen == 0 -> "Nothing of yours open · $all"
                b.mineOverdue > 0 -> "${b.mineOpen} of yours open, ${b.mineOverdue} overdue · $all"
                else -> "${b.mineOpen} of yours open · $all"
            }
            BoardUi(b.id, b.name, b.icon, b.colorHex, HomeFormat.health(b.status), detail, b.mineOverdue > 0)
        }
        val following = m.following.map { x ->
            FollowUi(
                id = x.id, who = x.who,
                line = listOf(HomeFormat.firstName(x.who?.name), x.text).filter { it.isNotEmpty() }.joinToString(" "),
                detail = listOfNotNull(x.task?.title, RelTime.text(x.at, now)).joinToString(" · "),
                ref = x.task?.let { it.key.ifEmpty { it.id } },
            )
        }
        return MineUi(week, maxOf(1, week.maxOfOrNull { it.count } ?: 1), m.overdue.size, blocking, review, done, time, boards, following)
    }

    private fun taskSet(source: TaskSetSource, h: HomeData?, m: MyHomeData?, people: Map<String, Person>, me: String?, today: String, overrides: Map<String, Boolean>): TaskSetUi {
        val tasks = when (source) {
            TaskSetSource.Overdue -> h?.overdue.orEmpty().map { it.toWork(people, me) }
            TaskSetSource.Soon -> (h?.dueToday.orEmpty() + h?.upcoming.orEmpty()).map { it.toWork(people, me) }
            TaskSetSource.MineOverdue -> m?.overdue.orEmpty().map { it.toWork(people, me) }
            TaskSetSource.DoneLately -> m?.done?.tasks.orEmpty().map { t -> t.copy(done = overrides[t.id] ?: t.done).toWork(people, me) }
            is TaskSetSource.Day -> m?.week?.firstOrNull { it.iso == source.iso }?.tasks.orEmpty().map { it.toWork(people, me) }
        }.sortedWith(TaskSets.order)
        return TaskSetUi(source, source.title, TaskSets.summary(tasks, today), tasks, tasks.map { it.boardId }.distinct().size)
    }
}
