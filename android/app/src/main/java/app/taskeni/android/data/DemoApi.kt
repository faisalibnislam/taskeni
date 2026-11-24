package app.taskeni.android.data

import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardList
import app.taskeni.android.model.BoardListRef
import app.taskeni.android.model.BoardSummary
import app.taskeni.android.model.BoardTask
import app.taskeni.android.model.BoardsData
import app.taskeni.android.model.BoardsEntry
import app.taskeni.android.model.Checklist
import app.taskeni.android.model.ChecklistItem
import app.taskeni.android.model.CreatedId
import app.taskeni.android.model.FlagResult
import app.taskeni.android.model.HomeCounts
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.HomeWorkspace
import app.taskeni.android.model.InboxComment
import app.taskeni.android.model.InboxItem
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.InboxTask
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.MyBoard
import app.taskeni.android.model.MyDay
import app.taskeni.android.model.MyDone
import app.taskeni.android.model.MyDoneWeek
import app.taskeni.android.model.MyFollowing
import app.taskeni.android.model.MyHomeData
import app.taskeni.android.model.MyRow
import app.taskeni.android.model.MyTime
import app.taskeni.android.model.MyTimeBoard
import app.taskeni.android.model.MyTimeDay
import app.taskeni.android.model.Person
import app.taskeni.android.model.Reminder
import app.taskeni.android.model.ReminderCreated
import app.taskeni.android.model.TaskActivity
import app.taskeni.android.model.TaskComment
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.model.TaskRef
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.model.TasksData
import app.taskeni.android.model.WorkspaceRef
import app.taskeni.android.network.ApiException
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.time.LocalDate
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Sample data on the device (demo mode): the same workspace as the iOS `--demo-data` ("Taskeni Team",
 * Priya Shah, the Marketing, Website and Operations boards), with dates relative to today. Edits change
 * this in-memory world, so screens react as they would against the server; nothing leaves the device.
 */
@Singleton
class DemoApi @Inject constructor() : TaskeniApi {
    private val mutex = Mutex()
    private var world = DemoWorld.make(LocalDate.now())

    /** Minimum latency, so loading states are visible but brief. */
    private suspend fun <T> io(block: DemoWorld.() -> T): T {
        delay(60)
        return mutex.withLock { world.block() }
    }

    fun reset(today: LocalDate = LocalDate.now()) { world = DemoWorld.make(today) }

    override suspend fun home() = io { home() }
    override suspend fun myHome(today: LocalDate, offsetMinutes: Int) = io { myHome() }
    override suspend fun boards() = io { boardsData() }
    override suspend fun board(id: String) = io { boardDetail(id) }
    override suspend fun people() = io { people }
    override suspend fun task(id: String) = io { taskDetail(id) }
    override suspend fun myTasks(due: String?, includeDone: Boolean) = io { TasksData(today.toString(), mine().filter { includeDone || !it.done }.map { summary(it) }) }
    override suspend fun search(query: String, limit: Int) = io {
        val q = query.lowercase()
        tasks.filter { it.title.lowercase().contains(q) || it.key.lowercase().contains(q) || it.description.lowercase().contains(q) }
            .take(limit).map { summary(it).copy(match = "title") }
    }
    override suspend fun inbox(pageSize: Int, before: Double?) = io {
        val all = inbox.sortedByDescending { it.at }
        val from = if (before == null) all else all.filter { it.at < before }
        val page = from.take(pageSize)
        InboxPage(unread = inbox.count { !it.read && !it.archived }, items = page, reminders = reminders, next = if (from.size > pageSize) page.last().at else null)
    }
    override suspend fun setRead(ids: List<String>?, all: Boolean, read: Boolean) = io { flag(ids, all) { it.copy(read = read) } }
    override suspend fun setArchived(ids: List<String>?, all: Boolean, archived: Boolean) = io { flag(ids, all) { it.copy(archived = archived, read = true) } }
    override suspend fun setBookmarked(ids: List<String>, bookmarked: Boolean) = io { flag(ids, false) { it.copy(bookmarked = bookmarked) } }

    override suspend fun createTask(task: NewTask, clientKey: String) = io {
        tasks.firstOrNull { it.clientKey == clientKey }?.let { return@io summary(it) }
        val board = boards.firstOrNull { it.id == task.board || it.name.equals(task.board, true) } ?: throw ApiException.Rejected("No board called ${task.board}.")
        val list = board.lists.firstOrNull { it.id == task.list || it.name.equals(task.list, true) } ?: board.lists.first()
        val n = nextKey++
        val t = DemoTask(
            id = "t_new$n", key = "TSK-$n", title = task.title, boardId = board.id, listId = list.id,
            order = (tasks.filter { it.listId == list.id }.maxOfOrNull { it.order } ?: 0.0) + 1,
            dueDate = task.dueDate, dueTime = task.dueTime, priority = task.priority ?: "none",
            assigneeIds = task.assignees?.map { if (it == "me") ME else it } ?: listOf(ME),
            labelIds = task.labels?.mapNotNull { name -> board.labels.firstOrNull { it.name.equals(name, true) }?.id } ?: emptyList(),
            description = task.description ?: "", clientKey = clientKey,
        )
        tasks = tasks + t
        summary(t)
    }

    override suspend fun updateTask(id: String, patch: TaskPatch) = io {
        val t = find(id)
        val board = boards.first { it.id == t.boardId }
        var next = t.copy(
            title = patch.title ?: t.title,
            description = patch.description ?: t.description,
            dueDate = if (patch.dueDate != null) patch.dueDate.value else t.dueDate,
            dueTime = if (patch.dueTime != null) patch.dueTime.value else t.dueTime,
            startDate = if (patch.startDate != null) patch.startDate.value else t.startDate,
            priority = patch.priority ?: t.priority,
            assigneeIds = patch.assignees?.map { it.id } ?: t.assigneeIds,
            labelIds = patch.labels?.map { it.id } ?: t.labelIds,
            listId = patch.listId ?: t.listId,
        )
        if (patch.done != null) next = next.copy(done = patch.done, completedAt = if (patch.done) System.currentTimeMillis().toDouble() else null,
            listId = if (patch.done && board.completionListId != null && patch.listId == null) board.completionListId else next.listId)
        replace(next)
        summary(next)
    }

    override suspend fun moveTask(id: String, listId: String, index: Int?) = io {
        val t = find(id)
        val board = boards.first { it.id == t.boardId }
        val others = tasks.filter { it.listId == listId && it.id != t.id }.sortedBy { it.order }
        val at = (index ?: others.size).coerceIn(0, others.size)
        val reordered = others.toMutableList().apply { add(at, t.copy(listId = listId)) }
        val done = when (listId) { board.completionListId -> true; else -> if (t.listId == board.completionListId) false else t.done }
        reordered.forEachIndexed { i, x -> replace(x.copy(order = i.toDouble(), done = if (x.id == t.id) done else x.done)) }
        summary(find(id))
    }

    override suspend fun addChecklistItem(taskId: String, text: String, checklistId: String?) = io {
        val t = find(taskId)
        val lists = t.checklists.ifEmpty { listOf(Checklist("cl_${t.id}", "Checklist")) }
        val target = lists.firstOrNull { it.id == checklistId } ?: lists.first()
        val item = ChecklistItem("ci_${System.nanoTime()}", text)
        replace(t.copy(checklists = lists.map { if (it.id == target.id) it.copy(items = it.items + item) else it }))
        CreatedId(item.id, checklist = target.id)
    }

    override suspend fun setChecklistItem(taskId: String, itemId: String, done: Boolean?, text: String?, remove: Boolean) = io {
        val t = find(taskId)
        replace(t.copy(checklists = t.checklists.map { c ->
            c.copy(items = c.items.mapNotNull { if (it.id != itemId) it else if (remove) null else it.copy(done = done ?: it.done, text = text ?: it.text) })
        }))
    }

    override suspend fun addComment(taskId: String, body: String) = io {
        val t = find(taskId)
        replace(t.copy(comments = t.comments + TaskComment("c_${System.nanoTime()}", person(ME), body, System.currentTimeMillis().toDouble(), mine = true)))
    }

    override suspend fun likeComment(commentId: String, liked: Boolean) = io {
        var result = liked to 0
        tasks = tasks.map { t ->
            t.copy(comments = t.comments.map { c ->
                if (c.id != commentId) c else c.copy(liked = liked, likes = (c.likes + if (liked) 1 else -1).coerceAtLeast(0)).also { result = it.liked to it.likes }
            })
        }
        result
    }

    override suspend fun addReminder(taskId: String, atMillis: Long) = io {
        val r = Reminder("r_${System.nanoTime()}", find(taskId).id, atMillis.toDouble())
        reminders = reminders.filter { it.taskId != r.taskId } + r
        ReminderCreated(r.id, r.taskId, r.at)
    }

    override suspend fun deleteReminder(id: String) = io { reminders = reminders.filter { it.id != id } }

    override suspend fun addList(boardId: String, name: String) = io {
        val l = BoardList("l_${System.nanoTime()}", name)
        boards = boards.map { if (it.id == boardId) it.copy(lists = it.lists + l) else it }
        CreatedId(l.id, name)
    }

    override suspend fun renameList(listId: String, name: String) = io {
        boards = boards.map { b -> b.copy(lists = b.lists.map { if (it.id == listId) it.copy(name = name) else it }) }
    }

    override suspend fun revokeToken() = Unit

    override suspend fun apply(ops: List<SyncOp>) = io {
        for (op in ops) when (op.collection) {
            "stars" -> starred = if (op.delete) starred - op.id else starred + op.id
            "tasks" -> {
                val t = tasks.firstOrNull { it.id == op.id } ?: continue
                val f = op.fields.orEmpty()
                if (f.containsKey("estimate")) replace(t.copy(estimate = (f["estimate"] as? Number)?.toInt()))
            }
        }
    }

    /** Convex reads the core screens don't need; feature fixtures answer here in demo mode. */
    override suspend fun query(function: String, args: JsonObject): JsonElement = io { DemoConvex.query(function, args) ?: JsonNull }
    override suspend fun mutation(function: String, args: JsonObject): JsonElement = io { JsonNull }
    override suspend fun action(function: String, args: JsonObject): JsonElement = io { JsonNull }

    companion object {
        const val ME = "u_priya"
    }
}

/** Demo answers for Convex queries, filled in by features (Settings, Keni, Team, …). */
object DemoConvex {
    private val handlers = mutableMapOf<String, (JsonObject) -> JsonElement>()
    fun register(function: String, handler: (JsonObject) -> JsonElement) { handlers[function] = handler }
    fun query(function: String, args: JsonObject): JsonElement? = handlers[function]?.invoke(args)
}

internal data class DemoTask(
    val id: String,
    val key: String,
    val title: String,
    val boardId: String,
    val listId: String,
    val order: Double,
    val done: Boolean = false,
    val priority: String = "none",
    val dueDate: String? = null,
    val dueTime: String? = null,
    val startDate: String? = null,
    val assigneeIds: List<String> = listOf(DemoApi.ME),
    val labelIds: List<String> = emptyList(),
    val description: String = "",
    val checklists: List<Checklist> = emptyList(),
    val comments: List<TaskComment> = emptyList(),
    val estimate: Int? = null,
    val completedAt: Double? = null,
    val clientKey: String? = null,
)

internal data class DemoBoard(
    val id: String,
    val name: String,
    val icon: String,
    val colorHex: String,
    val private: Boolean,
    val lists: List<BoardList>,
    val labels: List<LabelTag>,
    val completionListId: String?,
    val description: String = "",
)

internal class DemoWorld(val today: LocalDate) {
    val people = listOf(
        Person("u_priya", "Priya Shah", "teal", role = "owner", email = "priya@example.com"),
        Person("u_marco", "Marco Ruiz", "blue", role = "admin"),
        Person("u_dana", "Dana Fisk", "orange", role = "member"),
        Person("u_jun", "Jun Wei", "amber", role = "member"),
        Person("u_amara", "Amara Cole", "lavender", role = "member"),
    )
    var boards = listOf(
        DemoBoard("b_marketing", "Marketing", "megaphone", "#FFCBAF", false,
            listOf(BoardList("l_m1", "To do"), BoardList("l_m2", "In progress"), BoardList("l_m3", "Review", wipLimit = 3), BoardList("l_m4", "Done")),
            listOf(LabelTag("lb_launch", "Launch", "melon"), LabelTag("lb_design", "Design", "lavender"), LabelTag("lb_copy", "Copy", "blue"), LabelTag("lb_social", "Social", "green")),
            "l_m4", "Campaigns, launches and everything we publish."),
        DemoBoard("b_website", "Website", "code", "#C1D9FF", false,
            listOf(BoardList("l_w1", "Backlog"), BoardList("l_w2", "This week"), BoardList("l_w3", "Shipped")),
            listOf(LabelTag("lb_wcopy", "Copy", "blue"), LabelTag("lb_wdesign", "Design", "lavender"), LabelTag("lb_bug", "Bug", "red")),
            "l_w3", "taskeni.app: pages, copy and fixes."),
        DemoBoard("b_operations", "Operations", "briefcase", "#A8EABD", true,
            listOf(BoardList("l_o1", "To do"), BoardList("l_o2", "Doing"), BoardList("l_o3", "Done")),
            listOf(LabelTag("lb_fin", "Finance", "green"), LabelTag("lb_team", "Team", "amber")),
            "l_o3", "Invoices, venues and the team."),
    )
    var starred = setOf("b_marketing")
    var nextKey = 40
    var reminders = emptyList<Reminder>()

    private fun day(n: Long) = today.plusDays(n).toString()
    private val now = System.currentTimeMillis().toDouble()

    var tasks: List<DemoTask> = listOf(
        DemoTask("t1", "TSK-9", "Send October invoices", "b_operations", "l_o1", 1.0, priority = "high", dueDate = day(-2), labelIds = listOf("lb_fin"),
            checklists = listOf(Checklist("cl1", "Checklist", listOf(ChecklistItem("i1", "Agency retainer", true), ChecklistItem("i2", "Northlight project"), ChecklistItem("i3", "Expenses"))))),
        DemoTask("t2", "TSK-11", "Reply to the venue about catering", "b_operations", "l_o2", 1.0, dueDate = day(-1), assigneeIds = listOf("u_priya", "u_dana")),
        DemoTask("t3", "TSK-12", "Write the launch brief", "b_marketing", "l_m2", 1.0, priority = "urgent", dueDate = day(0), dueTime = "15:00",
            assigneeIds = listOf("u_priya", "u_marco"), labelIds = listOf("lb_launch"),
            description = "One page: who it's for, the three messages, channels and dates.\n\n**Due before** the kickoff on Thursday.",
            checklists = listOf(Checklist("cl3", "Checklist", listOf(ChecklistItem("i31", "Audience and problem", true), ChecklistItem("i32", "Key messages", true), ChecklistItem("i33", "Channel plan"), ChecklistItem("i34", "Dates and owners")))),
            comments = listOf(
                TaskComment("c31", Person("u_marco", "Marco Ruiz", "blue"), "@Priya I added the pricing notes to the doc. Can you check the second message?", System.currentTimeMillis() - 9 * 60_000.0, likes = 1),
                TaskComment("c32", Person("u_priya", "Priya Shah", "teal"), "On it. I'll have a draft by lunch.", System.currentTimeMillis() - 4 * 60_000.0, mine = true),
            ), estimate = 120),
        DemoTask("t4", "TSK-15", "Review pricing page copy", "b_website", "l_w2", 1.0, priority = "medium", dueDate = day(0), labelIds = listOf("lb_wcopy")),
        DemoTask("t5", "TSK-17", "Approve homepage hero, round two", "b_website", "l_w2", 2.0, dueDate = day(0), assigneeIds = listOf("u_priya", "u_jun"), labelIds = listOf("lb_wdesign")),
        DemoTask("t6", "TSK-20", "Record the product tour", "b_marketing", "l_m2", 2.0, priority = "high", dueDate = day(1), assigneeIds = listOf("u_priya", "u_amara"), labelIds = listOf("lb_launch")),
        DemoTask("t7", "TSK-21", "Draft September product notes", "b_marketing", "l_m1", 1.0, priority = "medium", dueDate = day(3), labelIds = listOf("lb_copy")),
        DemoTask("t8", "TSK-24", "Book venue for team offsite", "b_operations", "l_o1", 2.0, dueDate = day(4), labelIds = listOf("lb_team")),
        DemoTask("t9", "TSK-26", "Press kit screenshots", "b_website", "l_w1", 1.0, priority = "low", dueDate = day(6), labelIds = listOf("lb_wdesign")),
        DemoTask("t10", "TSK-30", "Customer story: Northlight", "b_marketing", "l_m1", 2.0),
        DemoTask("t11", "TSK-31", "Audit color contrast", "b_website", "l_w1", 2.0, dueDate = day(14)),
        DemoTask("t12", "TSK-33", "Collect quotes for the launch page", "b_marketing", "l_m1", 3.0, assigneeIds = listOf("u_dana"), labelIds = listOf("lb_copy")),
        DemoTask("t13", "TSK-34", "Social posts for launch week", "b_marketing", "l_m3", 1.0, dueDate = day(2), assigneeIds = listOf("u_jun"), labelIds = listOf("lb_social", "lb_launch")),
        DemoTask("t14", "TSK-8", "Final pricing decision", "b_marketing", "l_m4", 1.0, done = true, dueDate = day(-3), completedAt = System.currentTimeMillis() - 86_400_000.0),
        DemoTask("t15", "TSK-6", "Pick the launch date", "b_marketing", "l_m4", 2.0, done = true, completedAt = System.currentTimeMillis() - 3 * 86_400_000.0),
        DemoTask("t16", "TSK-28", "Fix the signup form on Safari", "b_website", "l_w2", 3.0, priority = "high", dueDate = day(1), assigneeIds = listOf("u_marco"), labelIds = listOf("lb_bug")),
        DemoTask("t17", "TSK-14", "New footer links", "b_website", "l_w3", 1.0, done = true, completedAt = System.currentTimeMillis() - 2 * 3_600_000.0),
        DemoTask("t18", "TSK-27", "Laptop for Amara", "b_operations", "l_o2", 2.0, dueDate = day(5), assigneeIds = listOf("u_dana"), labelIds = listOf("lb_team")),
    )

    var inbox: List<InboxItem> = listOf(
        InboxItem("n1", "mention", "mentioned you on", now - 9 * 60_000, actor = person("u_marco"), task = inboxTask("t3"),
            comment = InboxComment("c31", "@Priya I added the pricing notes to the doc. Can you check the second message?", likes = 1), boardId = "b_marketing"),
        InboxItem("n2", "assigned", "assigned you to", now - 52 * 60_000, actor = person("u_dana"), task = inboxTask("t6"), boardId = "b_marketing"),
        InboxItem("n3", "comment", "commented on", now - 3 * 3_600_000.0, actor = person("u_jun"), task = inboxTask("t5"),
            comment = InboxComment("c51", "Second round is up. I went with the darker background."), boardId = "b_website"),
        InboxItem("n4", "deadline", "is due tomorrow", now - 26 * 3_600_000.0, read = true, task = inboxTask("t6"), boardId = "b_marketing"),
        InboxItem("n5", "moved", "moved to Review", now - 30 * 3_600_000.0, read = true, actor = person("u_jun"), task = inboxTask("t13"), boardId = "b_marketing"),
        InboxItem("n6", "done", "completed", now - 50 * 3_600_000.0, read = true, bookmarked = true, actor = person("u_marco"), task = inboxTask("t14"), boardId = "b_marketing"),
    )

    fun person(id: String) = people.first { it.id == id }.copy(role = null, email = null)

    private fun inboxTask(taskId: String): InboxTask {
        val t = tasks.first { it.id == taskId }
        val b = boards.first { it.id == t.boardId }
        return InboxTask(t.id, t.key, t.title, b.id, b.name, b.icon, null, b.colorHex, b.lists.first { it.id == t.listId }.name,
            t.done, t.dueDate, t.dueTime, t.assigneeIds.map { person(it) }, DemoApi.ME in t.assigneeIds)
    }

    fun find(id: String) = tasks.firstOrNull { it.id == id || it.key.equals(id, true) } ?: throw ApiException.NotFound("No task $id.")
    fun replace(t: DemoTask) { tasks = tasks.map { if (it.id == t.id) t else it } }
    fun mine() = tasks.filter { DemoApi.ME in it.assigneeIds }

    fun flag(ids: List<String>?, all: Boolean, edit: (InboxItem) -> InboxItem): FlagResult {
        val set = ids?.toSet().orEmpty()
        val changed = inbox.filter { all || it.id in set }.map { it.id }
        inbox = inbox.map { if (it.id in changed) edit(it) else it }
        return FlagResult(changed.size, changed)
    }

    fun summary(t: DemoTask): TaskSummary {
        val b = boards.first { it.id == t.boardId }
        val tags = t.labelIds.mapNotNull { id -> b.labels.firstOrNull { it.id == id } }
        return TaskSummary(
            id = t.id, key = t.key, title = t.title, board = b.name, boardId = b.id, list = b.lists.first { it.id == t.listId }.name, listId = t.listId,
            assignees = t.assigneeIds.map { person(it).name }, priority = t.priority, labels = tags.map { it.name }, labelTags = tags,
            dueDate = t.dueDate, dueTime = t.dueTime, done = t.done,
        )
    }

    fun home(): HomeData {
        val open = mine().filter { !it.done }
        val t = today.toString()
        val week = today.plusDays(7).toString()
        val overdue = open.filter { it.dueDate != null && it.dueDate < t }
        val dueToday = open.filter { it.dueDate == t }
        val upcoming = open.filter { it.dueDate != null && it.dueDate > t && it.dueDate <= week }
        val later = open.filter { it.dueDate == null || it.dueDate > week }
        return HomeData(
            today = t,
            workspace = HomeWorkspace("ws_demo", "Taskeni Team", "owner", "pro"),
            me = person(DemoApi.ME).copy(email = "priya@example.com"),
            counts = HomeCounts(overdue.size, dueToday.size, upcoming.size, later.size, doneToday = mine().count { it.done && (it.completedAt ?: 0.0) > System.currentTimeMillis() - 86_400_000 },
                assigned = mine().size, assignedDone = mine().count { it.done }),
            overdue = overdue.sortedBy { it.dueDate }.map(::summary),
            dueToday = dueToday.map(::summary),
            upcoming = upcoming.sortedBy { it.dueDate }.map(::summary),
            later = later.map(::summary),
            boards = boards.mapIndexed { i, b ->
                val bt = tasks.filter { it.boardId == b.id }
                BoardSummary(b.id, b.name, b.icon, null, b.colorHex, b.private, b.id in starred, bt.count { !it.done }, bt.count { it.done },
                    bt.count { !it.done && it.dueDate != null && it.dueDate < t }, sidebarOrder = i.toDouble(), description = b.description)
            },
            unread = inbox.count { !it.read && !it.archived },
        )
    }

    fun boardsData() = BoardsData(
        WorkspaceRef("ws_demo", "Taskeni Team", "owner"),
        listOf(WorkspaceRef("ws_demo", "Taskeni Team", "owner"), WorkspaceRef("ws_side", "Side projects", "member")),
        boards.map { b -> BoardsEntry(b.id, b.name, b.icon, null, b.colorHex, b.private, null, b.id in starred, b.lists.map { BoardListRef(it.id, it.name) }) },
    )

    fun boardDetail(id: String): BoardDetail {
        val b = boards.firstOrNull { it.id == id || it.name.equals(id, true) } ?: throw ApiException.NotFound("No board $id.")
        val bt = tasks.filter { it.boardId == b.id }
        val t = today.toString()
        val listIndex = b.lists.withIndex().associate { it.value.id to it.index }
        return BoardDetail(
            id = b.id, name = b.name, description = b.description, icon = b.icon, colorHex = b.colorHex, private = b.private, completionListId = b.completionListId,
            lists = b.lists.map { l -> l.copy(open = bt.count { it.listId == l.id && !it.done }, total = bt.count { it.listId == l.id }) },
            labels = b.labels, people = people.map { it.copy(email = null) },
            open = bt.count { !it.done }, done = bt.count { it.done }, overdue = bt.count { !it.done && it.dueDate != null && it.dueDate < t },
            tasks = bt.sortedWith(compareBy({ listIndex[it.listId] ?: 0 }, { it.order })).map { x ->
                val items = x.checklists.flatMap { it.items }
                BoardTask(x.id, x.key, x.title, x.listId, x.order, x.done, x.priority, x.dueDate, x.dueTime, x.startDate, x.assigneeIds, x.labelIds,
                    items.count { it.done }, items.size, files = if (x.id == "t3") 2 else 0, completedAt = x.completedAt, createdAt = now - 5 * 86_400_000)
            },
        )
    }

    fun taskDetail(id: String): TaskDetail {
        val t = find(id)
        val s = summary(t)
        val tracked = if (t.id == "t3") 45 else 0
        return TaskDetail(
            id = s.id, key = s.key, title = s.title, board = s.board, boardId = s.boardId, list = s.list, listId = s.listId,
            assignees = s.assignees, priority = s.priority, labels = s.labels, labelTags = s.labelTags, dueDate = s.dueDate, dueTime = s.dueTime, done = s.done,
            description = t.description, startDate = t.startDate, createdAt = now - 5 * 86_400_000, createdBy = "Marco Ruiz",
            people = t.assigneeIds.map { person(it) }, checklists = t.checklists,
            subtasks = if (t.id == "t3") listOf(TaskRef("t13", "TSK-34", "Social posts for launch week")) else emptyList(),
            blockedBy = if (t.id == "t6") listOf(TaskRef("t3", "TSK-12", "Write the launch brief")) else emptyList(),
            estimateMinutes = t.estimate, trackedMinutes = tracked,
            timeLogs = if (tracked > 0) listOf(app.taskeni.android.model.TimeLog("tl1", DemoApi.ME, "Priya Shah", 45, now - 2 * 3_600_000, true)) else emptyList(),
            files = if (t.id == "t3") listOf(
                app.taskeni.android.model.TaskFile("f1", "Launch brief v2.pdf", "application/pdf", 482_000),
                app.taskeni.android.model.TaskFile("f2", "Hero options.png", "image/png", 1_240_000),
            ) else emptyList(),
            comments = t.comments,
            activity = listOf(
                TaskActivity("a1", "Marco Ruiz", "created this task", now - 5 * 86_400_000),
                TaskActivity("a2", "Priya Shah", "moved this to ${s.list}", now - 86_400_000),
            ),
        )
    }

    fun myHome(): MyHomeData {
        fun row(t: DemoTask): MyRow {
            val b = boards.first { it.id == t.boardId }
            return MyRow(t.id, t.key, t.title, b.id, b.name, b.lists.first { it.id == t.listId }.name, t.dueDate, t.dueTime, t.done, t.completedAt, null, t.assigneeIds, t.priority, b.icon, b.colorHex)
        }
        val start = today.minusDays(((today.dayOfWeek.value - 1)).toLong())
        val mine = mine()
        return MyHomeData(
            week = (0..6).map { i ->
                val d = start.plusDays(i.toLong())
                MyDay(d.toString(), d.dayOfWeek.value >= 6, mine.filter { it.dueDate == d.toString() }.map(::row))
            },
            overdue = mine.filter { !it.done && it.dueDate != null && it.dueDate < today.toString() }.map(::row),
            blocking = listOf(app.taskeni.android.model.MyBlocking(row(find("t3")), listOf(row(find("t6"))))),
            review = tasks.filter { it.listId == "l_m3" }.map(::row),
            done = MyDone(
                weeks = (0..7).map { MyDoneWeek(start.minusWeeks((7 - it).toLong()).toString(), listOf(3, 5, 4, 6, 2, 7, 5, 4)[it]) },
                tasks = tasks.filter { it.done }.map(::row), count = 4, usual = 5.0,
            ),
            time = MyTime(
                days = (0..6).map { MyTimeDay(start.plusDays(it.toLong()).toString(), listOf(95, 140, 60, 45, 0, 0, 0)[it]) },
                total = 340, boards = listOf(MyTimeBoard("b_marketing", "Marketing", "megaphone", "#FFCBAF", 210), MyTimeBoard("b_website", "Website", "code", "#C1D9FF", 130)),
                est = 480, logged = 340, estN = 6,
            ),
            boards = boards.map { b ->
                val bt = tasks.filter { it.boardId == b.id }
                val overdue = bt.count { !it.done && it.dueDate != null && it.dueDate < today.toString() }
                MyBoard(b.id, b.name, b.icon, null, b.colorHex, if (overdue > 1) "risk" else if (overdue == 1) "attention" else "good",
                    bt.count { !it.done }, bt.count { !it.done && DemoApi.ME in it.assigneeIds }, bt.count { !it.done && DemoApi.ME in it.assigneeIds && it.dueDate != null && it.dueDate < today.toString() })
            },
            following = listOf(
                MyFollowing("f1", "comment", "commented: Second round is up.", now - 3 * 3_600_000.0, person("u_jun"), row(find("t5"))),
                MyFollowing("f2", "moved", "moved it to Review", now - 30 * 3_600_000.0, person("u_jun"), row(find("t13"))),
            ),
        )
    }

    companion object {
        fun make(today: LocalDate) = DemoWorld(today)
    }
}

@Suppress("unused")
private fun jsonString(s: String) = JsonPrimitive(s)
