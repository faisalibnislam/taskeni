package app.taskeni.android.feature.home

import androidx.compose.runtime.Immutable
import app.taskeni.android.designsystem.TaskRowData
import app.taskeni.android.domain.DueText
import app.taskeni.android.model.HomeCounts
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.InboxItem
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.MyRow
import app.taskeni.android.model.Person
import app.taskeni.android.model.TaskSummary
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.roundToInt

/*
 * Home's and My tasks' logic without views (ports of HomeFormat, HomeGlanceCard.Numbers,
 * HomeTaskSetSheet.order and RelTime in apple/iOSApp). Pure JVM, unit-tested.
 */

/** A task as Home and My tasks show it: the shared row plus where it lives (for menus and links). */
@Immutable
data class WorkTask(
    val row: TaskRowData,
    val boardId: String,
    val board: String,
    val list: String = "",
) {
    val id: String get() = row.id
    /** The key when there is one (links and the server accept either). */
    val ref: String get() = row.key.ifEmpty { row.id }
}

fun TaskSummary.toWork(people: Map<String, Person>, me: String? = null): WorkTask = WorkTask(
    row = TaskRowData(
        id = id, key = key, title = title, done = done, priority = priority, dueDate = dueDate, dueTime = dueTime,
        detail = listOf(key, board).filter { it.isNotEmpty() }.joinToString(" · "),
        labels = labelTags,
        // Everyone else on the task (it's yours already, so your own avatar would only repeat).
        people = assignees.mapNotNull { name -> people.values.firstOrNull { it.name == name } }.filter { it.id != me },
    ),
    boardId = boardId, board = board, list = list,
)

fun MyRow.toWork(people: Map<String, Person>, me: String? = null): WorkTask = WorkTask(
    row = TaskRowData(
        id = id, key = key, title = title, done = done, priority = priority, dueDate = dueDate, dueTime = dueTime,
        detail = listOf(key, board).filter { it.isNotEmpty() }.joinToString(" · "),
        people = assigneeIds.filter { it != me }.mapNotNull { people[it] },
    ),
    boardId = boardId, board = board, list = list,
)

/** At a glance's numbers (the web's maths): open is every bucket; total and done come from the server when sent. */
@Immutable
data class GlanceNumbers(val done: Int, val total: Int, val open: Int, val overdue: Int, val soon: Int) {
    val fraction: Float get() = if (total > 0) done.toFloat() / total else 0f
    val percent: Int get() = (fraction * 100).roundToInt()

    companion object {
        fun of(c: HomeCounts): GlanceNumbers {
            val open = c.overdue + c.today + c.upcoming + c.later
            // Older servers send 0 for assigned; fall back to open + done today as iOS does.
            val total = if (c.assigned > 0) c.assigned else open + c.doneToday
            val done = if (c.assigned > 0) c.assignedDone else c.doneToday
            return GlanceNumbers(done, total, open, c.overdue, c.today + c.upcoming)
        }
    }
}

/** Your tasks' tabs. Later tasks with a date aren't on Home (they're on My tasks). */
enum class YourTasksTab(val label: String, val emptyTitle: String, val emptyMessage: String?) {
    All("All", "Nothing assigned to you", "Tasks assigned to you show up here, overdue first."),
    Overdue("Overdue", "Nothing overdue", "Every task assigned to you is still inside its due date."),
    Soon("Due soon", "Nothing due this week", null),
    NoDate("No date", "Everything has a date", "Every open task assigned to you carries a due date."),
    ;

    fun of(h: HomeData): List<TaskSummary> {
        val none = h.later.filter { it.dueDate == null }
        return when (this) {
            Overdue -> h.overdue
            Soon -> h.dueToday + h.upcoming
            NoDate -> none
            All -> h.overdue + h.dueToday + h.upcoming + none
        }
    }
}

object HomeFormat {
    /** "12m", "1.5h", "2h" (the web's fmtMinutes). */
    fun minutes(m: Int): String {
        if (m < 60) return "${m}m"
        val h = (m / 60.0 * 10).roundToInt() / 10.0
        return if (h == Math.floor(h)) "${h.toInt()}h" else String.format(Locale.US, "%.1fh", h)
    }

    /** A board's health label: risk, attention or good. */
    fun health(status: String): Health = when (status) {
        "risk" -> Health.Risk
        "attention" -> Health.Attention
        else -> Health.Good
    }

    enum class Health(val label: String) { Risk("At risk"), Attention("Needs attention"), Good("On track") }

    /** "Tue" for a day string. */
    fun weekday(iso: String, locale: Locale = Locale.getDefault()): String =
        DueText.date(iso)?.dayOfWeek?.getDisplayName(TextStyle.SHORT, locale) ?: iso

    fun dayOfMonth(iso: String): String = iso.takeLast(2).trimStart('0').ifEmpty { "0" }

    /** "Due today", "Due tomorrow", "Due Tue Nov 25" for a day of My week ahead. */
    fun dayTitle(iso: String, today: String, locale: Locale = Locale.getDefault()): String = when (DueText.days(today, iso)) {
        0 -> "Due today"
        1 -> "Due tomorrow"
        else -> "Due ${weekday(iso, locale)} ${DueText.short(iso)}"
    }

    fun count(n: Int, one: String, many: String = one + "s") = if (n == 1) "1 $one" else "$n $many"

    fun firstName(name: String?): String = name?.trim()?.split(Regex("\\s+"))?.firstOrNull().orEmpty()

    /** "Marco, Dana and Jun". */
    fun joinAnd(parts: List<String>): String = when (parts.size) {
        0 -> ""
        1 -> parts[0]
        else -> parts.dropLast(1).joinToString(", ") + " and " + parts.last()
    }

    /** "Good morning, Priya". */
    fun greeting(hour: Int, name: String?): String {
        val part = when (hour) {
            in 5..11 -> "Good morning"
            in 12..17 -> "Good afternoon"
            else -> "Good evening"
        }
        val first = firstName(name)
        return if (first.isEmpty()) part else "$part, $first"
    }

    /** "Monday, November 23". */
    fun longDate(iso: String, locale: Locale = Locale.getDefault()): String {
        val d = DueText.date(iso) ?: return iso
        val pattern = android.text.format.DateFormat.getBestDateTimePattern(locale, "EEEEMMMMd")
        return DateTimeFormatter.ofPattern(pattern, locale).format(d)
    }
}

/** "just now", "5 minutes ago", "3 hours ago", "yesterday", "4 days ago", else "Nov 3, 2026" (iOS RelTime). */
object RelTime {
    fun text(ms: Double, now: Long = System.currentTimeMillis(), zone: ZoneId = ZoneId.systemDefault()): String {
        val diff = ((now - ms) / 1000).toLong().coerceAtLeast(0)
        return when {
            diff < 60 -> "just now"
            diff < 3600 -> (diff / 60).let { if (it == 1L) "1 minute ago" else "$it minutes ago" }
            diff < 86_400 -> (diff / 3600).let { if (it == 1L) "1 hour ago" else "$it hours ago" }
            else -> {
                val then = Instant.ofEpochMilli(ms.toLong()).atZone(zone).toLocalDate()
                val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
                val days = today.toEpochDay() - then.toEpochDay()
                when {
                    days <= 1 -> "yesterday"
                    days < 7 -> "$days days ago"
                    else -> DateTimeFormatter.ofPattern("MMM d, yyyy", Locale.getDefault()).format(then)
                }
            }
        }
    }
}

/** Task lists opened from Home's cards (a glance well, a day, Done lately). */
sealed interface TaskSetSource {
    val title: String
    data object Overdue : TaskSetSource { override val title = "Overdue" }
    data object Soon : TaskSetSource { override val title = "Due in 7 days" }
    data object MineOverdue : TaskSetSource { override val title = "Your overdue tasks" }
    data object DoneLately : TaskSetSource { override val title = "Done lately" }
    data class Day(val iso: String, override val title: String) : TaskSetSource
}

object TaskSets {
    private fun rank(p: String) = when (p) { "urgent" -> 0; "high" -> 1; "medium" -> 2; "low" -> 3; else -> 9 }

    /** Undone first, then by due date (none last), then priority. */
    val order: Comparator<WorkTask> = Comparator { a, b ->
        val x = a.row
        val y = b.row
        when {
            x.done != y.done -> if (!x.done) -1 else 1
            x.dueDate != null && y.dueDate != null && x.dueDate != y.dueDate -> x.dueDate.compareTo(y.dueDate)
            x.dueDate == null && y.dueDate != null -> 1
            x.dueDate != null && y.dueDate == null -> -1
            else -> rank(x.priority).compareTo(rank(y.priority))
        }
    }

    /** "6 tasks · 2 boards · 1 overdue · 1 done". */
    fun summary(tasks: List<WorkTask>, today: String): String {
        val boards = tasks.map { it.boardId }.distinct().size
        val overdue = tasks.count { !it.row.done && (it.row.dueDate?.let { d -> DueText.days(today, d) } ?: 0) < 0 }
        val done = tasks.count { it.row.done }
        return buildList {
            add(HomeFormat.count(tasks.size, "task"))
            add(HomeFormat.count(boards, "board"))
            if (overdue > 0) add("$overdue overdue")
            if (done > 0) add("$done done")
        }.joinToString(" · ")
    }

    /** Every word must appear in the title, key, board or list. */
    fun matches(t: WorkTask, query: String): Boolean {
        val words = query.lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return true
        val hay = "${t.row.title} ${t.row.key} ${t.board} ${t.list}".lowercase()
        return words.all { hay.contains(it) }
    }
}

/** One task's notifications for Home's Inbox card. */
@Immutable
data class InboxGroup(
    val id: String,
    val taskRef: String?,
    val title: String,
    val line: String,
    val actor: Person?,
    val kind: String,
    val unread: Boolean,
    val unreadIds: List<String>,
)

@Immutable
data class InboxDigest(val loaded: Boolean, val top: List<InboxGroup>, val count: Int, val unread: Int)

object HomeInbox {
    /** One group per task (not archived), unread first, then newest; the first five. */
    fun digest(page: InboxPage?, now: Long = System.currentTimeMillis()): InboxDigest {
        if (page == null) return InboxDigest(false, emptyList(), 0, 0)
        val groups = page.items.filter { !it.archived }
            .groupBy { it.task?.id ?: it.id }
            .map { (key, items) ->
                val sorted = items.sortedByDescending { it.at }
                val shown = sorted.firstOrNull { !it.read } ?: sorted.first()
                Triple(key, sorted, shown)
            }
            .sortedWith(compareByDescending<Triple<String, List<InboxItem>, InboxItem>> { (_, items, _) -> items.any { !it.read } }
                .thenByDescending { it.second.first().at })
            .map { (key, items, n) ->
                InboxGroup(
                    id = key,
                    taskRef = n.task?.let { it.key.ifEmpty { it.id } },
                    title = n.task?.title ?: line(n),
                    line = "${line(n)} · ${RelTime.text(n.at, now)}",
                    actor = n.actor,
                    kind = n.kind,
                    unread = items.any { !it.read },
                    unreadIds = items.filter { !it.read }.map { it.id },
                )
            }
        return InboxDigest(true, groups.take(5), groups.size, page.unread)
    }

    /** "Marco mentioned you", "Is due tomorrow". */
    fun line(n: InboxItem): String {
        val who = HomeFormat.firstName(n.actor?.name)
        val text = n.text.removeSuffix(" on").removeSuffix(" to").trim()
        return if (who.isEmpty()) text.replaceFirstChar { it.uppercase() } else "$who $text"
    }
}

/** The local calendar day, for "today" in My time this week. */
internal fun localToday(zone: ZoneId = ZoneId.systemDefault()): String = LocalDate.now(zone).toString()
