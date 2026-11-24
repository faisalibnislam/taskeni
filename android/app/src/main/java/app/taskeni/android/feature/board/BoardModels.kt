package app.taskeni.android.feature.board

import androidx.compose.runtime.Immutable
import app.taskeni.android.data.NewTask
import app.taskeni.android.designsystem.TaskRowData
import app.taskeni.android.domain.DueStatus
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardTask
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.Person
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

/** The three views a board has in this phase (Table and Timeline come later). */
enum class BoardView(val wire: String, val label: String, val icon: String) {
    Board("board", "Board", "columns-3"),
    List("list", "List", "list"),
    Calendar("calendar", "Calendar", "calendar-days");

    companion object {
        fun of(wire: String?): BoardView? = entries.firstOrNull { it.wire == wire }
    }
}

/** A task as the board views show it, with everything derived up front (off the main thread). */
@Immutable
data class CardUi(
    val id: String,
    val key: String,
    val title: String,
    val done: Boolean,
    val priority: String,
    val listId: String,
    val listName: String,
    val dueDate: String?,
    val dueTime: String?,
    val due: DueStatus,
    val labels: List<LabelTag>,
    val people: List<Person>,
    val checklistDone: Int,
    val checklistTotal: Int,
    val subtasksDone: Int,
    val subtasksTotal: Int,
    val files: Int,
    val coverUrl: String?,
    /** Being created (not yet on the server): faded and not tappable. */
    val pending: Boolean,
    /** What TalkBack reads for the card. */
    val spoken: String,
    /** The same task as a list row (List and Calendar views). */
    val row: TaskRowData,
) {
    val hasMeta: Boolean get() = due.kind != DueStatus.Kind.NONE || priority != "none" || checklistTotal > 0 || subtasksTotal > 0 || files > 0
}

/** One list as a column. */
@Immutable
data class BoardColumn(
    val id: String,
    val name: String,
    val open: Int,
    val wipLimit: Int?,
    /** Moving a task here completes it. */
    val completes: Boolean,
    val cards: List<CardUi>,
) {
    val overLimit: Boolean get() = wipLimit != null && open > wipLimit
    /** "3" or "4/3" with a WIP limit. */
    val countText: String get() = if (wipLimit != null) "$open/$wipLimit" else "${cards.size}"
}

/** A section of the List view: a list's open tasks, or every done task. */
@Immutable
data class ListSection(val id: String, val title: String, val listId: String?, val rows: List<CardUi>) {
    val isDone: Boolean get() = id == DONE_SECTION

    companion object {
        const val DONE_SECTION = "done"
        const val UNDATED_SECTION = "undated"
    }
}

@Immutable
data class ListRef(val id: String, val name: String)

/** The board's tasks grouped for every view, rebuilt off the main thread when the board changes. */
@Immutable
data class BoardBuilt(
    val columns: List<BoardColumn>,
    val sections: List<ListSection>,
    val byDay: Map<String, List<CardUi>>,
    val undated: List<CardUi>,
    val lists: List<ListRef>,
    val total: Int,
)

/** An inline add being sent. */
@Immutable
data class PendingAdd(val tempId: String, val task: NewTask, val clientKey: String)

/** An inline add the server refused: kept as a draft on the board with Retry, as iOS. */
@Immutable
data class Draft(val id: String, val task: NewTask, val clientKey: String, val listName: String)

/** A day in the month grid. */
@Immutable
data class DayCell(
    val iso: String,
    val day: Int,
    val isToday: Boolean,
    val isSelected: Boolean,
    val tasks: List<CardUi>,
    /** A past day that still has open tasks. */
    val overdue: Boolean,
    val spoken: String,
)

@Immutable
data class CalendarModel(
    val month: YearMonth,
    val title: String,
    val isCurrentMonth: Boolean,
    val weekdays: List<String>,
    val weekdaysShort: List<String>,
    /** Rows of 7, padded with nulls before the 1st and after the last day. */
    val weeks: List<List<DayCell?>>,
    val selected: String,
    val selectedTitle: String,
    val selectedTasks: List<CardUi>,
    val undated: List<CardUi>,
)

/** Pure grouping and calendar math, shared by the view model and tests. */
object BoardBuilder {
    fun build(detail: BoardDetail, today: String, pending: List<PendingAdd> = emptyList()): BoardBuilt {
        val people = detail.people.associateBy { it.id }
        val labels = detail.labels.associateBy { it.id }
        val listNames = detail.lists.associate { it.id to it.name }
        val completes = detail.completionListId

        // Subtasks never show in a board view (as iOS and the web).
        val tasks = detail.tasks.filter { it.parentId == null }
        val cards = ArrayList<CardUi>(tasks.size + pending.size)
        tasks.mapTo(cards) { card(it, listNames[it.listId].orEmpty(), today, people, labels) }
        pending.mapTo(cards) { p -> pendingCard(p, listNames[p.task.list].orEmpty(), today, people, labels, detail.labels) }

        val orderById = tasks.associate { it.id to it.order }
        val byList = cards.groupBy { it.listId }.mapValues { (_, v) ->
            v.sortedWith(compareBy<CardUi>({ it.pending }, { orderById[it.id] ?: Double.MAX_VALUE }))
        }
        val columns = detail.lists.map { l ->
            val c = byList[l.id].orEmpty()
            BoardColumn(l.id, l.name, c.count { !it.done }, l.wipLimit, l.id == completes, c)
        }

        val sections = buildList {
            for (col in columns) {
                val open = col.cards.filter { !it.done }
                // The completion list only shows when something open sits in it.
                if (col.completes && open.isEmpty()) continue
                add(ListSection(col.id, col.name, col.id, open))
            }
            val completedAt = tasks.associate { it.id to (it.completedAt ?: 0.0) }
            val done = cards.filter { it.done }.sortedByDescending { completedAt[it.id] ?: 0.0 }
            if (done.isNotEmpty()) add(ListSection(ListSection.DONE_SECTION, "Done", null, done))
        }

        val dated = cards.filter { it.dueDate != null }
        val byDay = dated.groupBy { it.dueDate!! }.mapValues { (_, v) ->
            v.sortedWith(compareBy<CardUi>({ it.dueTime ?: "99" }, { orderById[it.id] ?: Double.MAX_VALUE }))
        }
        val undated = cards.filter { it.dueDate == null && !it.done }

        return BoardBuilt(columns, sections, byDay, undated, detail.lists.map { ListRef(it.id, it.name) }, tasks.size)
    }

    fun card(t: BoardTask, listName: String, today: String, people: Map<String, Person>, labels: Map<String, LabelTag>): CardUi {
        val due = DueStatus.of(t.dueDate, t.dueTime, t.done, today)
        val ps = t.assigneeIds.mapNotNull { people[it] }
        val ls = t.labelIds.mapNotNull { labels[it] }
        val spoken = spoken(t.title, t.done, t.priority, due, ls, ps, t.checklistDone, t.checklistTotal)
        return CardUi(
            id = t.id, key = t.key, title = t.title, done = t.done, priority = t.priority, listId = t.listId, listName = listName,
            dueDate = t.dueDate, dueTime = t.dueTime, due = due, labels = ls, people = ps,
            checklistDone = t.checklistDone, checklistTotal = t.checklistTotal, subtasksDone = t.subtasksDone, subtasksTotal = t.subtasksTotal,
            files = t.files, coverUrl = t.coverUrl, pending = false, spoken = spoken,
            row = TaskRowData(
                id = t.id, key = t.key, title = t.title, done = t.done, priority = t.priority, dueDate = t.dueDate, dueTime = t.dueTime,
                detail = listOf(t.key, listName).filter { it.isNotEmpty() }.joinToString(" · ").ifEmpty { null },
                labels = ls, people = ps,
                checklist = if (t.checklistTotal > 0) t.checklistDone to t.checklistTotal else null,
            ),
        )
    }

    private fun pendingCard(p: PendingAdd, listName: String, today: String, people: Map<String, Person>, labels: Map<String, LabelTag>, all: List<LabelTag>): CardUi {
        val t = BoardTask(
            id = p.tempId, title = p.task.title, listId = p.task.list.orEmpty(), priority = p.task.priority ?: "none",
            dueDate = p.task.dueDate, dueTime = p.task.dueTime, assigneeIds = p.task.assignees.orEmpty(),
            labelIds = p.task.labels.orEmpty().mapNotNull { n -> all.firstOrNull { it.name.equals(n, true) }?.id },
        )
        return card(t, listName, today, people, labels).let { it.copy(pending = true, spoken = it.spoken + ", saving") }
    }

    private fun spoken(title: String, done: Boolean, priority: String, due: DueStatus, labels: List<LabelTag>, people: List<Person>, cd: Int, ct: Int): String =
        buildList {
            add(title)
            if (done) add("done")
            if (due.kind != DueStatus.Kind.NONE && !done) add(due.spoken)
            if (priority != "none") add("${priority.replaceFirstChar { it.uppercase() }} priority")
            if (labels.isNotEmpty()) add(labels.joinToString { it.name })
            if (ct > 0) add("checklist $cd of $ct")
            if (people.isNotEmpty()) add("assigned to " + people.joinToString { it.name })
        }.joinToString(", ")

    // ---- Calendar ----

    /** The first day of the week: Monday, as iOS Taskeni's calendar. */
    val firstDay: DayOfWeek = DayOfWeek.MONDAY

    fun calendar(month: YearMonth, selected: String, today: String, byDay: Map<String, List<CardUi>>, undated: List<CardUi>, locale: Locale = Locale.getDefault()): CalendarModel {
        val todayDate = LocalDate.parse(today)
        val first = month.atDay(1)
        val lead = (first.dayOfWeek.value - firstDay.value + 7) % 7
        val cells = ArrayList<DayCell?>(42)
        repeat(lead) { cells.add(null) }
        val longDay = DateTimeFormatter.ofPattern("EEEE, MMMM d", locale)
        for (d in 1..month.lengthOfMonth()) {
            val date = month.atDay(d)
            val iso = date.toString()
            val tasks = byDay[iso].orEmpty()
            val overdue = date.isBefore(todayDate) && tasks.any { !it.done }
            val spoken = buildString {
                append(date.format(longDay))
                if (date == todayDate) append(", today")
                append(", ")
                append(if (tasks.size == 1) "1 task" else "${tasks.size} tasks")
                if (overdue) append(", overdue")
            }
            cells.add(DayCell(iso, d, date == todayDate, iso == selected, tasks, overdue, spoken))
        }
        while (cells.size % 7 != 0) cells.add(null)
        val days = (0 until 7).map { firstDay.plus(it.toLong()) }
        val sel = runCatching { LocalDate.parse(selected) }.getOrDefault(todayDate)
        return CalendarModel(
            month = month,
            title = month.atDay(1).format(DateTimeFormatter.ofPattern("MMMM yyyy", locale)),
            isCurrentMonth = YearMonth.from(todayDate) == month,
            weekdays = days.map { it.getDisplayName(TextStyle.NARROW, locale) },
            weekdaysShort = days.map { it.getDisplayName(TextStyle.SHORT, locale) },
            weeks = cells.chunked(7),
            selected = selected,
            selectedTitle = sel.format(longDay),
            selectedTasks = byDay[selected].orEmpty(),
            undated = undated,
        )
    }

    /** The day picked after paging to [month]: today when it's in that month, else the 1st. */
    fun selectionAfterPaging(month: YearMonth, today: String): String {
        val t = LocalDate.parse(today)
        return if (YearMonth.from(t) == month) today else month.atDay(1).toString()
    }

    /** Where a card lands in [list] at [index] (ignoring the card itself), or null when it wouldn't move. */
    fun effectiveMove(columns: List<BoardColumn>, taskId: String, toList: String, index: Int?): Int? {
        val target = columns.firstOrNull { it.id == toList } ?: return null
        val others = target.cards.count { it.id != taskId && !it.pending }
        val at = (index ?: others).coerceIn(0, others)
        val from = columns.firstOrNull { c -> c.cards.any { it.id == taskId } }
        if (from?.id == toList) {
            val current = from.cards.filter { !it.pending }.indexOfFirst { it.id == taskId }
            if (current == at) return null
        }
        return at
    }
}
