package app.taskeni.android.feature.inbox

import androidx.compose.runtime.Immutable
import app.taskeni.android.domain.DueStatus
import app.taskeni.android.model.InboxComment
import app.taskeni.android.model.InboxItem
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.InboxTask
import app.taskeni.android.model.Person
import app.taskeni.android.model.Reminder
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.TemporalAdjusters
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.roundToInt

/*
 * The Inbox's rules, ported from iOS `InboxModel` (Engine/InboxModel.swift) and `InboxActions.line`:
 * tabs, kinds, filters, one card per task (its updates newest first), and the day sections cards sit
 * in. No Compose and no Android: everything here is unit-tested.
 */

/** The Inbox's tabs (iOS `InboxModel.tabs`), with each one's empty state. */
enum class InboxTab(val wire: String, val label: String, val icon: String, val emptyTitle: String, val emptyMessage: String) {
    All("activity", "All", "inbox", "You're all caught up", "Assignments, mentions, comments on tasks you follow, and reminders land here."),
    Bookmarks("bookmarks", "Bookmarks", "bookmark", "No bookmarks yet", "Bookmark a card to keep it here, even after you archive the rest."),
    Mentioned("mentions", "Mentioned", "at-sign", "No mentions", "When someone tags you with @, it shows here."),
    Assigned("assigned", "Assigned to me", "user-plus", "Nothing newly assigned", "Tasks people assign to you show here."),
    Archive("archive", "Archive", "archive", "Nothing archived", "Archive cards you've dealt with. New updates bring them back.");

    /** Whether [n] belongs on this tab. */
    fun holds(n: InboxItem): Boolean = when (this) {
        Bookmarks -> n.bookmarked
        Mentioned -> !n.archived && n.kind == "mention"
        Assigned -> !n.archived && n.kind == "assigned"
        Archive -> n.archived
        All -> !n.archived
    }
}

/** A kind of update to filter by. "Alerts" covers team, system, automation and form updates. */
@Immutable
data class InboxKind(val value: String, val label: String, val icon: String, val match: Set<String>) {
    companion object {
        val all = listOf(
            InboxKind("comment", "Comments", "message-square", setOf("comment")),
            InboxKind("mention", "Mentions", "at-sign", setOf("mention")),
            InboxKind("assigned", "Assigned", "user-plus", setOf("assigned")),
            InboxKind("deadline", "Due dates", "clock", setOf("deadline")),
            InboxKind("nudge", "Nudges", "bell", setOf("nudge")),
            InboxKind("reminder", "Reminders", "alarm-clock", setOf("reminder")),
            InboxKind("alert", "Alerts", "triangle-alert", setOf("team", "system", "automation", "form")),
        )
        private val byRaw: Map<String, InboxKind> = all.flatMap { k -> k.match.map { it to k } }.toMap()
        fun of(raw: String): InboxKind? = byRaw[raw]
    }
}

/** What narrows the Inbox besides the tab: unread only, kinds, a person, a board and search words. */
@Immutable
data class InboxFilters(
    val unreadOnly: Boolean = false,
    val kinds: Set<String> = emptySet(),
    /** An actor's id, or null for anyone. */
    val person: String? = null,
    /** A board id, or null for every board. */
    val board: String? = null,
) {
    /** How many filters are on (the Filter button's badge). */
    val count: Int get() = (if (unreadOnly) 1 else 0) + kinds.size + (if (person != null) 1 else 0) + (if (board != null) 1 else 0)
}

/** One Inbox card: a task (or a lone update without one) and its updates, newest first. */
@Immutable
data class InboxGroup(val id: String, val task: InboxTask?, val items: List<InboxItem>) {
    val unread: Boolean get() = items.any { !it.read }
    val bookmarked: Boolean get() = items.any { it.bookmarked }
    val newest: InboxItem get() = items.first()
}

/** A person or board to filter by. */
@Immutable
data class InboxOption(val id: String, val name: String)

/** Counts per tab, each task's reminder, and the filters' people and boards, from one pass. */
@Immutable
data class InboxBase(
    val counts: Map<InboxTab, Int> = emptyMap(),
    val reminders: Map<String, Reminder> = emptyMap(),
    val people: List<InboxOption> = emptyList(),
    val boards: List<InboxOption> = emptyList(),
)

/** The cards for a tab and filters, and how many unread updates they hold. */
@Immutable
data class InboxList(val groups: List<InboxGroup> = emptyList(), val loadedUnread: Int = 0)

/** The day sections, newest first. */
enum class InboxDay(val title: String) { Today("Today"), Yesterday("Yesterday"), ThisWeek("This week"), Earlier("Earlier") }

/** A quick reminder time ("Later today", "Tomorrow", "Next Monday"). */
@Immutable
data class QuickReminder(val id: String, val label: String, val atMillis: Long, val time: String)

object InboxModel {
    fun words(query: String): List<String> = query.lowercase(Locale.ROOT).split(' ', '\t', '\n').filter { it.isNotEmpty() }

    /** Everything a search looks through: task title, key and board, who, what, and the comment. */
    fun searchText(n: InboxItem): String = listOfNotNull(
        n.task?.title, n.task?.key, n.task?.board, n.actor?.name, n.text, n.comment?.body,
    ).joinToString(" ").lowercase(Locale.ROOT)

    fun passes(n: InboxItem, tab: InboxTab, filters: InboxFilters, words: List<String>): Boolean {
        if (!tab.holds(n)) return false
        if (filters.kinds.isNotEmpty() && InboxKind.of(n.kind)?.value !in filters.kinds) return false
        if (filters.person != null && n.actor?.id != filters.person) return false
        if (filters.board != null && (n.task?.boardId ?: n.boardId) != filters.board) return false
        if (words.isNotEmpty()) {
            val hay = searchText(n)
            if (!words.all { hay.contains(it) }) return false
        }
        return true
    }

    /** One card per task (or per lone update), updates newest first, cards by their newest update. */
    fun list(all: List<InboxItem>, tab: InboxTab, filters: InboxFilters, words: List<String> = emptyList()): InboxList {
        val by = LinkedHashMap<String, MutableList<InboxItem>>()
        val tasks = HashMap<String, InboxTask?>()
        for (n in all) {
            if (!passes(n, tab, filters, words)) continue
            val id = n.task?.id ?: n.id
            by.getOrPut(id) { tasks[id] = n.task; mutableListOf() }.add(n)
        }
        var groups = by.map { (id, items) -> InboxGroup(id, tasks[id], items.sortedByDescending { it.at }) }
        if (filters.unreadOnly) groups = groups.filter { it.unread }
        groups = groups.sortedByDescending { it.newest.at }
        return InboxList(groups, groups.sumOf { g -> g.items.count { !it.read } })
    }

    fun base(page: InboxPage?): InboxBase {
        val all = page?.items.orEmpty()
        val sets = HashMap<InboxTab, HashSet<String>>()
        val people = LinkedHashMap<String, String>()
        val boards = LinkedHashMap<String, String>()
        for (n in all) {
            for (t in InboxTab.entries) {
                if (t.holds(n) && (t == InboxTab.Archive || t == InboxTab.Bookmarks || !n.read)) {
                    sets.getOrPut(t) { HashSet() }.add(n.task?.id ?: n.id)
                }
            }
            n.actor?.let { people.putIfAbsent(it.id, it.name) }
            n.task?.let { if (it.boardId.isNotEmpty()) boards.putIfAbsent(it.boardId, it.board) }
        }
        return InboxBase(
            counts = sets.mapValues { it.value.size },
            reminders = page?.reminders.orEmpty().associateBy { it.taskId },
            people = people.map { InboxOption(it.key, it.value) }.sortedBy { it.name.lowercase(Locale.ROOT) },
            boards = boards.map { InboxOption(it.key, it.value) },
        )
    }

    /** Which day section an update at [atMillis] falls in. "This week" is the five days before yesterday. */
    fun day(atMillis: Double, now: Instant, zone: ZoneId): InboxDay {
        val today = now.atZone(zone).toLocalDate()
        val date = Instant.ofEpochMilli(atMillis.toLong()).atZone(zone).toLocalDate()
        val days = today.toEpochDay() - date.toEpochDay()
        return when {
            days <= 0L -> InboxDay.Today
            days == 1L -> InboxDay.Yesterday
            days < 7L -> InboxDay.ThisWeek
            else -> InboxDay.Earlier
        }
    }

    /** The line an update reads as: "Marco Ruiz mentioned you", "Reminder for you", or the server's text. */
    fun line(n: InboxItem): String {
        val actor = n.actor?.name.orEmpty()
        if (n.task == null) return if (actor.isEmpty()) n.text else "$actor ${n.text}"
        return when (n.kind) {
            "comment" -> "$actor commented"
            "mention" -> "$actor mentioned you"
            "assigned" -> "$actor assigned you"
            "nudge" -> "$actor nudged you about this"
            "reminder" -> "Reminder for you"
            "deadline" -> n.text.replaceFirstChar { it.titlecase(Locale.ROOT) }
            else -> if (actor.isEmpty()) n.text.replaceFirstChar { it.titlecase(Locale.ROOT) } else "$actor ${n.text}"
        }.trim()
    }

    /** "just now", "5 minutes ago", "3 hours ago", "yesterday", "4 days ago", then "Nov 2, 2026" (iOS `RelTime`). */
    fun relativeTime(atMillis: Double, now: Instant, zone: ZoneId): String {
        val s = ((now.toEpochMilli() - atMillis) / 1000.0).roundToInt().coerceAtLeast(1)
        if (s < 60) return "just now"
        val m = (s / 60.0).roundToInt()
        if (m < 60) return if (m == 1) "1 minute ago" else "$m minutes ago"
        val h = (m / 60.0).roundToInt()
        if (h < 24) return if (h == 1) "1 hour ago" else "$h hours ago"
        val d = (h / 24.0).roundToInt()
        if (d < 7) return if (d == 1) "yesterday" else "$d days ago"
        return Instant.ofEpochMilli(atMillis.toLong()).atZone(zone).format(DateTimeFormatter.ofPattern("MMM d, yyyy", Locale.US))
    }

    /** "Tue, Nov 24, 3:00 PM": a reminder's time. */
    fun reminderText(atMillis: Double, zone: ZoneId): String =
        Instant.ofEpochMilli(atMillis.toLong()).atZone(zone).format(DateTimeFormatter.ofPattern("EEE, MMM d, h:mm a", Locale.US))

    /**
     * Quick reminder times: later today (three hours on, up to the quarter hour, same day only),
     * tomorrow at 9:00 and next Monday at 9:00.
     */
    fun quickReminders(now: Instant, zone: ZoneId): List<QuickReminder> {
        val here = now.atZone(zone)
        val laterMillis = (ceil((now.toEpochMilli() + 3 * 3_600_000L) / 900_000.0) * 900_000.0).toLong()
        val later = Instant.ofEpochMilli(laterMillis).atZone(zone)
        val tomorrow = here.toLocalDate().plusDays(1).atTime(9, 0).atZone(zone)
        val monday = here.toLocalDate().with(TemporalAdjusters.next(DayOfWeek.MONDAY)).atTime(9, 0).atZone(zone)
        return buildList {
            if (later.toLocalDate() == here.toLocalDate()) add(QuickReminder("later", "Later today", laterMillis, clock(later)))
            add(QuickReminder("tomorrow", "Tomorrow", tomorrow.toInstant().toEpochMilli(), clock(tomorrow)))
            add(QuickReminder("monday", "Next Monday", monday.toInstant().toEpochMilli(), clock(monday)))
        }
    }

    private fun clock(t: ZonedDateTime): String = t.format(DateTimeFormatter.ofPattern("h:mm a", Locale.US))

    /** The rows to turn unread again after Mark all read: what the server changed, minus rows that were read already. */
    fun undoMarkAll(changed: List<String>, before: List<InboxItem>): List<String> {
        val readBefore = before.filter { it.read }.mapTo(HashSet()) { it.id }
        return changed.filter { it !in readBefore }
    }

    // ---- Cards for the screen ----

    /** Builds the day sections of cards the screen draws (all text worked out here, not in composition). */
    fun sections(
        list: InboxList,
        base: InboxBase,
        expanded: Set<String>,
        tab: InboxTab,
        today: String,
        now: Instant,
        zone: ZoneId,
    ): List<InboxSection> {
        val out = LinkedHashMap<InboxDay, MutableList<InboxCardModel>>()
        for (g in list.groups) {
            out.getOrPut(day(g.newest.at, now, zone)) { mutableListOf() }.add(card(g, base, expanded, tab, today, now, zone))
        }
        return InboxDay.entries.mapNotNull { d -> out[d]?.let { InboxSection(d, it) } }
    }

    fun card(g: InboxGroup, base: InboxBase, expanded: Set<String>, tab: InboxTab, today: String, now: Instant, zone: ZoneId): InboxCardModel {
        val t = g.task
        val isExpanded = g.id in expanded
        val shown = if (isExpanded) g.items else g.items.take(3)
        val reminder = t?.let { base.reminders[it.id] }
        return InboxCardModel(
            id = g.id,
            taskId = t?.id,
            taskKey = t?.key?.ifEmpty { null },
            title = t?.title ?: line(g.newest),
            meta = t?.let { listOf(it.key, it.board, it.list).filter { s -> s.isNotEmpty() }.joinToString(" · ") },
            boardId = t?.boardId,
            boardIcon = t?.boardIcon,
            boardColorHex = t?.boardColorHex,
            done = t?.done == true,
            due = t?.takeIf { !it.done && it.dueDate != null }?.let { DueStatus.of(it.dueDate, it.dueTime, false, today) },
            assignees = t?.assignees.orEmpty(),
            mine = t?.mine == true,
            unread = g.unread,
            bookmarked = g.bookmarked,
            archived = tab == InboxTab.Archive,
            updates = shown.map { n ->
                InboxUpdateModel(
                    id = n.id,
                    actor = n.actor,
                    icon = InboxKind.of(n.kind)?.icon ?: "bell",
                    line = line(n),
                    time = relativeTime(n.at, now, zone),
                    read = n.read,
                    comment = n.comment,
                )
            },
            hiddenUpdates = if (isExpanded) 0 else (g.items.size - shown.size),
            canCollapse = isExpanded && g.items.size > 3,
            reminderId = reminder?.id,
            reminderText = reminder?.let { "Reminder ${reminderText(it.at, zone)}" },
            itemIds = g.items.map { it.id },
            unreadIds = g.items.filter { !it.read }.map { it.id },
            newestId = g.newest.id,
        )
    }
}

/** A day's cards. */
@Immutable
data class InboxSection(val day: InboxDay, val cards: List<InboxCardModel>)

/** Everything one card shows and acts on. */
@Immutable
data class InboxCardModel(
    val id: String,
    val taskId: String?,
    val taskKey: String?,
    val title: String,
    /** "TSK-12 · Marketing · Doing". */
    val meta: String?,
    val boardId: String?,
    val boardIcon: String?,
    val boardColorHex: String?,
    val done: Boolean,
    val due: DueStatus?,
    val assignees: List<Person>,
    /** Assigned to me (Mark done is offered). */
    val mine: Boolean,
    val unread: Boolean,
    val bookmarked: Boolean,
    /** Shown on the Archive tab (actions move it back). */
    val archived: Boolean,
    val updates: List<InboxUpdateModel>,
    /** Earlier updates hidden behind "Show N earlier updates". */
    val hiddenUpdates: Int,
    val canCollapse: Boolean,
    val reminderId: String?,
    val reminderText: String?,
    val itemIds: List<String>,
    val unreadIds: List<String>,
    val newestId: String,
)

/** One update on a card. */
@Immutable
data class InboxUpdateModel(
    val id: String,
    val actor: Person?,
    val icon: String,
    val line: String,
    val time: String,
    val read: Boolean,
    val comment: InboxComment?,
)

/** Today as "YYYY-MM-DD" in [zone] (for due badges). */
internal fun todayIn(zone: ZoneId, now: Instant): String = LocalDate.ofInstant(now, zone).toString()
