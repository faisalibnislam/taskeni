package app.taskeni.android.feature.mytasks

import android.content.Context
import androidx.compose.runtime.Immutable
import app.taskeni.android.feature.home.WorkTask
import app.taskeni.android.feature.home.toWork
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.MyHomeData
import app.taskeni.android.model.Person
import app.taskeni.android.model.TaskSummary
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.time.Instant
import java.time.ZoneId
import javax.inject.Inject
import javax.inject.Singleton

/** My tasks' sort orders (iOS "myTasksSort"). */
enum class MyTasksSort(val wire: String, val label: String) {
    Due("due", "Due date"), Priority("priority", "Priority"), Board("board", "Board");

    companion object {
        fun of(wire: String?) = entries.firstOrNull { it.wire == wire } ?: Due
    }
}

/** Board ("" = all), priority ("" = any) and sort, kept on the device as on iOS. */
@Immutable
data class MyTasksFilter(val board: String = "", val priority: String = "", val sort: MyTasksSort = MyTasksSort.Due) {
    val active: Int get() = (if (board.isEmpty()) 0 else 1) + (if (priority.isEmpty()) 0 else 1)
}

@Singleton
class MyTasksPrefs @Inject constructor(@ApplicationContext context: Context) {
    private val prefs = context.getSharedPreferences("my_tasks", Context.MODE_PRIVATE)
    private val _filter = MutableStateFlow(
        MyTasksFilter(prefs.getString("board", "").orEmpty(), prefs.getString("priority", "").orEmpty(), MyTasksSort.of(prefs.getString("sort", null))),
    )
    val filter: StateFlow<MyTasksFilter> = _filter.asStateFlow()

    fun set(f: MyTasksFilter) {
        _filter.value = f
        prefs.edit().putString("board", f.board).putString("priority", f.priority).putString("sort", f.sort.wire).apply()
    }
}

/** A group's dot colour, mapped to the palette in the view. */
enum class GroupTone { Danger, Highlight, Info, Neutral, Faint }

@Immutable
data class TaskGroup(val id: String, val title: String, val tone: GroupTone, val tasks: List<WorkTask>)

/** My tasks' grouping, filters and sorting (iOS MyTasksModel), plus "Completed today". */
object MyTasksModel {
    private fun rank(p: String) = when (p) { "urgent" -> 0; "high" -> 1; "medium" -> 2; "low" -> 3; else -> 9 }

    /** Stable sorts: by priority (none last) or board name; "due" keeps the server's order. */
    fun sorted(list: List<TaskSummary>, sort: MyTasksSort): List<TaskSummary> = when (sort) {
        MyTasksSort.Priority -> list.sortedBy { rank(it.priority) }
        MyTasksSort.Board -> list.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.board })
        MyTasksSort.Due -> list
    }

    /** Open tasks in Overdue, Today, Next 7 days, Later (dated) and No due date; empty groups dropped. */
    fun groups(h: HomeData, filter: MyTasksFilter, people: Map<String, Person>, me: String?): List<TaskGroup> {
        fun keep(t: TaskSummary) = !t.done && (filter.board.isEmpty() || t.boardId == filter.board) && (filter.priority.isEmpty() || t.priority == filter.priority)
        val raw = listOf(
            Triple("overdue", "Overdue", GroupTone.Danger) to h.overdue,
            Triple("today", "Today", GroupTone.Highlight) to h.dueToday,
            Triple("soon", "Next 7 days", GroupTone.Info) to h.upcoming,
            Triple("later", "Later", GroupTone.Neutral) to h.later.filter { it.dueDate != null },
            Triple("none", "No due date", GroupTone.Faint) to h.later.filter { it.dueDate == null },
        )
        return raw.mapNotNull { (meta, tasks) ->
            val list = sorted(tasks.filter(::keep), filter.sort)
            if (list.isEmpty()) null else TaskGroup(meta.first, meta.second, meta.third, list.map { it.toWork(people, me) })
        }
    }

    /**
     * Done today: tasks checked off here (still in Home's lists, marked done) and what My work says
     * you finished today. [overrides] are local re-opens not yet reflected in My work.
     */
    fun completedToday(
        h: HomeData,
        m: MyHomeData?,
        people: Map<String, Person>,
        me: String?,
        overrides: Map<String, Boolean>,
        zone: ZoneId = ZoneId.systemDefault(),
        localDay: String,
    ): List<WorkTask> {
        val fromHome = (h.overdue + h.dueToday + h.upcoming + h.later).filter { it.done }.map { it.toWork(people, me) }
        val seen = fromHome.mapTo(HashSet()) { it.id }
        val fromMine = m?.done?.tasks.orEmpty()
            .filter { t -> t.id !in seen && t.completedAt?.let { Instant.ofEpochMilli(it.toLong()).atZone(zone).toLocalDate().toString() == localDay } == true }
            .map { t -> t.copy(done = overrides[t.id] ?: t.done).toWork(people, me) }
            .filter { it.row.done }
        return fromHome + fromMine
    }

    /** "Assigned to you across 3 boards". */
    fun boardsLine(groups: List<TaskGroup>): String {
        val n = groups.flatMap { it.tasks }.map { it.boardId }.distinct().size
        return if (n == 1) "Assigned to you on 1 board" else "Assigned to you across $n boards"
    }

    /** "11 open · 2 completed". */
    fun counts(h: HomeData): String {
        val c = h.counts
        val open = c.overdue + c.today + c.upcoming + c.later
        val done = if (c.assigned > 0) c.assignedDone else c.doneToday
        return "$open open · $done completed"
    }

    fun priorityLabel(p: String): String = when (p) {
        "" -> "Any priority"
        else -> p.replaceFirstChar { it.uppercase() }
    }
}
