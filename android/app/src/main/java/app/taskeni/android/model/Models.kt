package app.taskeni.android.model

import androidx.compose.runtime.Immutable
import kotlinx.serialization.Serializable

/*
 * The REST API's shapes (docs/android/api-contract.md §3). JSON keys are snake_case on the wire;
 * `Json.Rest` maps them to these camelCase properties. Times are epoch milliseconds (Double: some are
 * fractional), dates are "YYYY-MM-DD", times "HH:MM".
 *
 * Every class is @Immutable with List fields that are never mutated, so Compose can skip them.
 */

@Immutable @Serializable
data class Person(
    val id: String,
    val name: String = "",
    val color: String? = null,
    /** A data URL (only sent when under 60 KB). */
    val avatar: String? = null,
    val role: String? = null,
    val email: String? = null,
)

@Immutable @Serializable
data class LabelTag(val id: String = "", val name: String, val tone: String? = null)

@Immutable @Serializable
data class TaskRef(val id: String, val key: String = "", val title: String = "", val done: Boolean = false)

enum class Priority(val wire: String, val rank: Int) {
    None("none", 0), Low("low", 1), Medium("medium", 2), High("high", 3), Urgent("urgent", 4);

    companion object {
        fun of(wire: String?): Priority = entries.firstOrNull { it.wire == wire } ?: None
    }
}

@Immutable @Serializable
data class TaskSummary(
    val id: String,
    val key: String = "",
    val title: String = "",
    val board: String = "",
    val boardId: String = "",
    val list: String = "",
    val listId: String = "",
    /** Names. */
    val assignees: List<String> = emptyList(),
    val priority: String = "none",
    val labels: List<String> = emptyList(),
    val labelTags: List<LabelTag> = emptyList(),
    val dueDate: String? = null,
    val dueTime: String? = null,
    val done: Boolean = false,
    val listEnteredAt: Double? = null,
    val snoozedUntil: Double? = null,
    val url: String? = null,
    val parent: TaskRef? = null,
    /** Search only: where it matched ("title", "description", "comment") and the snippet. */
    val match: String? = null,
    val snippet: String? = null,
)

// ---- GET /home ----

@Immutable @Serializable
data class HomeWorkspace(val id: String, val name: String = "", val role: String? = null, val plan: String? = null, val avatar: String? = null)

@Immutable @Serializable
data class HomeCounts(
    val overdue: Int = 0, val today: Int = 0, val upcoming: Int = 0, val later: Int = 0,
    val doneToday: Int = 0, val assigned: Int = 0, val assignedDone: Int = 0,
)

@Immutable @Serializable
data class BoardSummary(
    val id: String,
    val name: String = "",
    val icon: String? = null,
    val color: String? = null,
    val colorHex: String? = null,
    val private: Boolean = false,
    val starred: Boolean = false,
    val open: Int = 0,
    val done: Int = 0,
    val overdue: Int = 0,
    val categoryId: String? = null,
    val sidebarOrder: Double? = null,
    val starOrder: Double? = null,
    val description: String? = null,
    val category: String? = null,
)

@Immutable @Serializable
data class Category(val id: String, val name: String = "")

@Immutable @Serializable
data class RunningTimer(val id: String, val key: String = "", val title: String = "", val board: String = "", val boardId: String = "", val startedAt: Double = 0.0)

@Immutable @Serializable
data class HomeData(
    val today: String,
    val workspace: HomeWorkspace? = null,
    val me: Person? = null,
    val counts: HomeCounts = HomeCounts(),
    val overdue: List<TaskSummary> = emptyList(),
    val dueToday: List<TaskSummary> = emptyList(),
    val upcoming: List<TaskSummary> = emptyList(),
    val later: List<TaskSummary> = emptyList(),
    val boards: List<BoardSummary> = emptyList(),
    val categories: List<Category> = emptyList(),
    val unread: Int = 0,
    val runningTimer: RunningTimer? = null,
)

// ---- GET /home/mine ----

@Immutable @Serializable
data class MyRow(
    val id: String,
    val key: String = "",
    val title: String = "",
    val boardId: String = "",
    val board: String = "",
    val list: String = "",
    val dueDate: String? = null,
    val dueTime: String? = null,
    val done: Boolean = false,
    val completedAt: Double? = null,
    val updatedAt: Double? = null,
    val assigneeIds: List<String> = emptyList(),
    val priority: String = "none",
    val boardIcon: String? = null,
    val boardColorHex: String? = null,
)

@Immutable @Serializable
data class MyDay(val iso: String, val weekend: Boolean = false, val tasks: List<MyRow> = emptyList())

@Immutable @Serializable
data class MyBlocking(val task: MyRow, val waiting: List<MyRow> = emptyList())

@Immutable @Serializable
data class MyDoneWeek(val from: String, val n: Int = 0)

@Immutable @Serializable
data class MyDone(val weeks: List<MyDoneWeek> = emptyList(), val tasks: List<MyRow> = emptyList(), val count: Int = 0, val usual: Double? = null)

@Immutable @Serializable
data class MyTimeDay(val iso: String, val min: Int = 0)

@Immutable @Serializable
data class MyTimeBoard(val id: String, val name: String = "", val icon: String? = null, val colorHex: String? = null, val min: Int = 0)

@Immutable @Serializable
data class MyTime(
    val days: List<MyTimeDay> = emptyList(),
    val total: Int = 0,
    val boards: List<MyTimeBoard> = emptyList(),
    val est: Int = 0,
    val logged: Int = 0,
    val estN: Int = 0,
)

@Immutable @Serializable
data class MyBoard(
    val id: String,
    val name: String = "",
    val icon: String? = null,
    val color: String? = null,
    val colorHex: String? = null,
    /** "risk", "attention" or "good". */
    val status: String = "good",
    val open: Int = 0,
    val mineOpen: Int = 0,
    val mineOverdue: Int = 0,
)

@Immutable @Serializable
data class MyFollowing(val id: String, val focus: String? = null, val text: String = "", val at: Double = 0.0, val who: Person? = null, val task: MyRow? = null)

@Immutable @Serializable
data class MyHomeData(
    val week: List<MyDay> = emptyList(),
    val overdue: List<MyRow> = emptyList(),
    val blocking: List<MyBlocking> = emptyList(),
    val review: List<MyRow> = emptyList(),
    val done: MyDone = MyDone(),
    val time: MyTime = MyTime(),
    val boards: List<MyBoard> = emptyList(),
    val following: List<MyFollowing> = emptyList(),
)

// ---- Boards ----

@Immutable @Serializable
data class BoardListRef(val id: String, val name: String = "")

@Immutable @Serializable
data class BoardsEntry(
    val id: String,
    val name: String = "",
    val icon: String? = null,
    val color: String? = null,
    val colorHex: String? = null,
    val private: Boolean = false,
    val category: String? = null,
    val starred: Boolean = false,
    val lists: List<BoardListRef> = emptyList(),
)

@Immutable @Serializable
data class WorkspaceRef(val id: String, val name: String = "", val role: String? = null)

@Immutable @Serializable
data class BoardsData(val workspace: WorkspaceRef? = null, val workspaces: List<WorkspaceRef> = emptyList(), val boards: List<BoardsEntry> = emptyList())

@Immutable @Serializable
data class BoardList(val id: String, val name: String = "", val open: Int = 0, val total: Int = 0, val wipLimit: Int? = null)

@Immutable @Serializable
data class BoardTask(
    val id: String,
    val key: String = "",
    val title: String = "",
    val listId: String = "",
    val order: Double = 0.0,
    val done: Boolean = false,
    val priority: String = "none",
    val dueDate: String? = null,
    val dueTime: String? = null,
    val startDate: String? = null,
    val assigneeIds: List<String> = emptyList(),
    val labelIds: List<String> = emptyList(),
    val checklistDone: Int = 0,
    val checklistTotal: Int = 0,
    val subtasksDone: Int = 0,
    val subtasksTotal: Int = 0,
    val parentId: String? = null,
    /** Attachment count. */
    val files: Int = 0,
    val coverUrl: String? = null,
    val createdAt: Double? = null,
    val completedAt: Double? = null,
)

@Immutable @Serializable
data class BoardDetail(
    val id: String,
    val name: String = "",
    val description: String = "",
    val icon: String? = null,
    val color: String? = null,
    val colorHex: String? = null,
    val private: Boolean = false,
    val completionListId: String? = null,
    val lists: List<BoardList> = emptyList(),
    val labels: List<LabelTag> = emptyList(),
    val people: List<Person> = emptyList(),
    val open: Int = 0,
    val done: Int = 0,
    val overdue: Int = 0,
    val url: String? = null,
    val tasks: List<BoardTask> = emptyList(),
)

// ---- Task detail ----

@Immutable @Serializable
data class ChecklistItem(val id: String, val text: String = "", val done: Boolean = false)

@Immutable @Serializable
data class Checklist(val id: String, val title: String = "", val items: List<ChecklistItem> = emptyList())

@Immutable @Serializable
data class TaskTimer(val userId: String? = null, val startedAt: Double? = null)

@Immutable @Serializable
data class TimeLog(val id: String = "", val userId: String = "", val userName: String = "", val minutes: Int = 0, val at: Double = 0.0, val mine: Boolean = false)

@Immutable @Serializable
data class TaskFile(val id: String, val name: String = "", val mime: String? = null, val size: Long? = null, val url: String? = null)

@Immutable @Serializable
data class TaskComment(
    val id: String,
    val author: Person,
    val body: String = "",
    val at: Double = 0.0,
    val edited: Boolean = false,
    val mine: Boolean = false,
    val likes: Int = 0,
    val liked: Boolean = false,
)

@Immutable @Serializable
data class TaskActivity(val id: String, val who: String = "", val text: String = "", val at: Double = 0.0)

@Immutable @Serializable
data class TaskDetail(
    val id: String,
    val key: String = "",
    val title: String = "",
    val board: String = "",
    val boardId: String = "",
    val list: String = "",
    val listId: String = "",
    val assignees: List<String> = emptyList(),
    val priority: String = "none",
    val labels: List<String> = emptyList(),
    val labelTags: List<LabelTag> = emptyList(),
    val dueDate: String? = null,
    val dueTime: String? = null,
    val done: Boolean = false,
    val url: String? = null,
    val parent: TaskRef? = null,
    val description: String = "",
    val startDate: String? = null,
    val createdAt: Double? = null,
    val createdBy: String? = null,
    val people: List<Person> = emptyList(),
    val checklists: List<Checklist> = emptyList(),
    val subtasks: List<TaskRef> = emptyList(),
    val blockedBy: List<TaskRef> = emptyList(),
    val estimateMinutes: Int? = null,
    val trackedMinutes: Int = 0,
    val timer: TaskTimer? = null,
    val timeLogs: List<TimeLog> = emptyList(),
    val files: List<TaskFile> = emptyList(),
    val comments: List<TaskComment> = emptyList(),
    val activity: List<TaskActivity> = emptyList(),
    val canEdit: Boolean = true,
) {
    fun summary(): TaskSummary = TaskSummary(
        id = id, key = key, title = title, board = board, boardId = boardId, list = list, listId = listId,
        assignees = assignees, priority = priority, labels = labels, labelTags = labelTags,
        dueDate = dueDate, dueTime = dueTime, done = done, url = url, parent = parent,
    )
}

// ---- Inbox ----

@Immutable @Serializable
data class InboxTask(
    val id: String,
    val key: String = "",
    val title: String = "",
    val boardId: String = "",
    val board: String = "",
    val boardIcon: String? = null,
    val boardColor: String? = null,
    val boardColorHex: String? = null,
    val list: String = "",
    val done: Boolean = false,
    val dueDate: String? = null,
    val dueTime: String? = null,
    val assignees: List<Person> = emptyList(),
    val mine: Boolean = false,
)

@Immutable @Serializable
data class InboxComment(val id: String, val body: String = "", val likes: Int = 0, val liked: Boolean = false, val likedBy: List<String> = emptyList())

@Immutable @Serializable
data class InboxItem(
    val id: String,
    /** "comment", "mention", "assigned", "due", "done", "moved", … */
    val kind: String = "",
    val text: String = "",
    val at: Double = 0.0,
    val read: Boolean = false,
    val archived: Boolean = false,
    val bookmarked: Boolean = false,
    val boardId: String? = null,
    val actor: Person? = null,
    val task: InboxTask? = null,
    val comment: InboxComment? = null,
)

@Immutable @Serializable
data class Reminder(val id: String, val taskId: String = "", val at: Double = 0.0)

@Immutable @Serializable
data class InboxPage(
    val unread: Int = 0,
    val items: List<InboxItem> = emptyList(),
    val reminders: List<Reminder> = emptyList(),
    /** Cursor for the next page: pass back exactly. */
    val next: Double? = null,
)

@Immutable @Serializable
data class FlagResult(val changed: Int = 0, val ids: List<String> = emptyList())

// ---- Misc ----

@Immutable @Serializable
data class Me(val id: String, val name: String = "", val email: String? = null, val workspace: WorkspaceRef? = null)

@Immutable @Serializable
data class PeopleData(val people: List<Person> = emptyList())

@Immutable @Serializable
data class TasksData(val today: String? = null, val tasks: List<TaskSummary> = emptyList())

@Immutable @Serializable
data class SearchData(val results: List<TaskSummary> = emptyList())

@Immutable @Serializable
data class CreatedId(val id: String, val name: String? = null, val checklist: String? = null)

@Immutable @Serializable
data class ReminderCreated(val id: String, val taskId: String? = null, val at: Double? = null)
