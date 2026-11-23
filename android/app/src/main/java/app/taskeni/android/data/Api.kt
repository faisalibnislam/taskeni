package app.taskeni.android.data

import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardsData
import app.taskeni.android.model.CreatedId
import app.taskeni.android.model.FlagResult
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.MyHomeData
import app.taskeni.android.model.PeopleData
import app.taskeni.android.model.Person
import app.taskeni.android.model.ReminderCreated
import app.taskeni.android.model.SearchData
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.model.TasksData
import app.taskeni.android.network.RestClient
import app.taskeni.android.network.Wire
import app.taskeni.android.network.json
import app.taskeni.android.network.toJson
import app.taskeni.android.session.ConvexSession
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import java.time.LocalDate

/** A value to set, where `null` inside means "clear" (dates and times). */
@JvmInline value class Change<out T>(val value: T)

/**
 * A partial edit of a task. Only the non-null fields are sent. Assignees and labels carry both what the
 * server wants (ids, label names) and what the UI shows (names, tags), so the edit can be applied to
 * every cached copy at once.
 */
data class TaskPatch(
    val title: String? = null,
    val description: String? = null,
    val dueDate: Change<String?>? = null,
    val dueTime: Change<String?>? = null,
    val startDate: Change<String?>? = null,
    val priority: String? = null,
    val assignees: List<Person>? = null,
    val labels: List<LabelTag>? = null,
    val listId: String? = null,
    val listName: String? = null,
    val done: Boolean? = null,
) {
    fun toJson(): JsonObject = JsonObject(buildMap {
        title?.let { put("title", it.toJson()) }
        description?.let { put("description", it.toJson()) }
        dueDate?.let { put("due_date", it.value.toJson()) }
        dueTime?.let { put("due_time", it.value.toJson()) }
        startDate?.let { put("start_date", it.value.toJson()) }
        priority?.let { put("priority", it.toJson()) }
        assignees?.let { a -> put("assignees", a.map { it.id }.toJson()) }
        labels?.let { l -> put("labels", l.map { it.name }.toJson()) }
        listId?.let { put("list", it.toJson()) }
        done?.let { put("done", it.toJson()) }
    })

    val isEmpty: Boolean get() = toJson().isEmpty()
}

/** POST /tasks. `labels` are names; `assignees` member ids (or "me"). */
@Serializable
data class NewTask(
    val board: String,
    val title: String,
    val list: String? = null,
    val description: String? = null,
    val assignees: List<String>? = null,
    val dueDate: String? = null,
    val dueTime: String? = null,
    val startDate: String? = null,
    val priority: String? = null,
    val labels: List<String>? = null,
)

/** One write for Convex `sync:apply` (`{c, id, op, f}`). */
data class SyncOp(val collection: String, val id: String, val fields: Map<String, Any?>? = null, val delete: Boolean = false) {
    fun toJson(): JsonObject = json(
        "c" to collection, "id" to id, "op" to if (delete) "del" else "put",
        *(if (fields != null && !delete) arrayOf("f" to fields) else emptyArray()),
    )
}

/**
 * Everything the app asks the backend. [RemoteApi] talks to Taskeni; [DemoApi] answers from sample
 * data on the device. Screens never call this directly: they go through the repositories.
 */
interface TaskeniApi {
    suspend fun home(): HomeData
    suspend fun myHome(today: LocalDate, offsetMinutes: Int): MyHomeData
    suspend fun boards(): BoardsData
    suspend fun board(id: String): BoardDetail
    suspend fun people(): List<Person>
    suspend fun task(id: String): TaskDetail
    suspend fun myTasks(due: String? = null, includeDone: Boolean = false): TasksData
    suspend fun search(query: String, limit: Int = 40): List<TaskSummary>
    suspend fun inbox(pageSize: Int, before: Double?): InboxPage
    suspend fun setRead(ids: List<String>?, all: Boolean, read: Boolean): FlagResult
    suspend fun setArchived(ids: List<String>?, all: Boolean, archived: Boolean): FlagResult
    suspend fun setBookmarked(ids: List<String>, bookmarked: Boolean): FlagResult
    suspend fun createTask(task: NewTask, clientKey: String): TaskSummary
    suspend fun updateTask(id: String, patch: TaskPatch): TaskSummary
    suspend fun moveTask(id: String, listId: String, index: Int?): TaskSummary
    suspend fun addChecklistItem(taskId: String, text: String, checklistId: String?): CreatedId
    suspend fun setChecklistItem(taskId: String, itemId: String, done: Boolean? = null, text: String? = null, remove: Boolean = false)
    suspend fun addComment(taskId: String, body: String)
    suspend fun likeComment(commentId: String, liked: Boolean): Pair<Boolean, Int>
    suspend fun addReminder(taskId: String, atMillis: Long): ReminderCreated
    suspend fun deleteReminder(id: String)
    suspend fun addList(boardId: String, name: String): CreatedId
    suspend fun renameList(listId: String, name: String)
    suspend fun revokeToken()

    /** Convex `sync:apply`: the single write path for everything REST doesn't cover. */
    suspend fun apply(ops: List<SyncOp>)
    suspend fun query(function: String, args: JsonObject = JsonObject(emptyMap())): JsonElement
    suspend fun mutation(function: String, args: JsonObject = JsonObject(emptyMap())): JsonElement
    suspend fun action(function: String, args: JsonObject = JsonObject(emptyMap())): JsonElement
}

class RemoteApi(private val rest: RestClient, private val convex: ConvexSession) : TaskeniApi {
    override suspend fun home() = rest.get(listOf("home"), out = HomeData.serializer())

    override suspend fun myHome(today: LocalDate, offsetMinutes: Int) =
        rest.get(listOf("home", "mine"), mapOf("today" to today.toString(), "offset" to offsetMinutes.toString()), MyHomeData.serializer())

    override suspend fun boards() = rest.get(listOf("boards"), out = BoardsData.serializer())

    override suspend fun board(id: String) = rest.get(listOf("boards", id), mapOf("tasks" to "1"), BoardDetail.serializer())

    override suspend fun people() = rest.get(listOf("people"), out = PeopleData.serializer()).people

    override suspend fun task(id: String) = rest.get(listOf("tasks", id, "detail"), out = TaskDetail.serializer())

    override suspend fun myTasks(due: String?, includeDone: Boolean) =
        rest.get(listOf("tasks"), mapOf("mine" to "1", "due" to due, "include_done" to if (includeDone) "1" else null), TasksData.serializer())

    override suspend fun search(query: String, limit: Int) =
        rest.get(listOf("tasks"), mapOf("q" to query, "limit" to limit.toString()), SearchData.serializer()).results

    override suspend fun inbox(pageSize: Int, before: Double?) =
        rest.get(listOf("notifications"), mapOf("page_size" to pageSize.toString(), "before" to before?.let { Wire.plain(it) }), InboxPage.serializer())

    override suspend fun setRead(ids: List<String>?, all: Boolean, read: Boolean) =
        rest.post(listOf("notifications", "read"), flagBody(ids, all, "read", read), FlagResult.serializer())

    override suspend fun setArchived(ids: List<String>?, all: Boolean, archived: Boolean) =
        rest.post(listOf("notifications", "archive"), flagBody(ids, all, "archived", archived), FlagResult.serializer())

    override suspend fun setBookmarked(ids: List<String>, bookmarked: Boolean) =
        rest.post(listOf("notifications", "bookmark"), json("ids" to ids, "bookmarked" to bookmarked), FlagResult.serializer())

    private fun flagBody(ids: List<String>?, all: Boolean, key: String, value: Boolean) =
        if (all) json("all" to true, key to value) else json("ids" to (ids ?: emptyList<String>()), key to value)

    override suspend fun createTask(task: NewTask, clientKey: String): TaskSummary {
        val body = Wire.rest.encodeToJsonElement(NewTask.serializer(), task) as JsonObject
        return rest.post(listOf("tasks"), JsonObject(body + ("client_key" to clientKey.toJson())), TaskSummary.serializer())
    }

    override suspend fun updateTask(id: String, patch: TaskPatch) = rest.patch(listOf("tasks", id), patch.toJson(), TaskSummary.serializer())

    /** Replays a stored PATCH body (offline queue). */
    suspend fun updateTaskJson(id: String, body: JsonObject) = rest.patch(listOf("tasks", id), body, TaskSummary.serializer())

    override suspend fun moveTask(id: String, listId: String, index: Int?) =
        rest.post(listOf("tasks", id, "move"), json("list" to listId, *(index?.let { arrayOf("index" to it) } ?: emptyArray())), TaskSummary.serializer())

    override suspend fun addChecklistItem(taskId: String, text: String, checklistId: String?) =
        rest.post(listOf("tasks", taskId, "checklist-items"), json("text" to text, *(checklistId?.let { arrayOf("checklist" to it) } ?: emptyArray())), CreatedId.serializer())

    override suspend fun setChecklistItem(taskId: String, itemId: String, done: Boolean?, text: String?, remove: Boolean) {
        val body = JsonObject(buildMap {
            put("item", itemId.toJson())
            done?.let { put("done", it.toJson()) }
            text?.let { put("text", it.toJson()) }
            if (remove) put("remove", true.toJson())
        })
        rest.postIgnoring(listOf("tasks", taskId, "checklist"), body)
    }

    override suspend fun addComment(taskId: String, body: String) {
        rest.postIgnoring(listOf("tasks", taskId, "comments"), json("body" to body))
    }

    override suspend fun likeComment(commentId: String, liked: Boolean): Pair<Boolean, Int> {
        val r = rest.post(listOf("comments", commentId, "like"), json("liked" to liked), JsonObject.serializer())
        return (r["liked"]?.jsonPrimitive?.booleanOrNull ?: liked) to (r["likes"]?.jsonPrimitive?.intOrNull ?: 0)
    }

    override suspend fun addReminder(taskId: String, atMillis: Long) =
        rest.post(listOf("inbox", "reminders"), json("task" to taskId, "at" to atMillis), ReminderCreated.serializer())

    override suspend fun deleteReminder(id: String) = rest.delete(listOf("inbox", "reminders", id))

    override suspend fun addList(boardId: String, name: String) = rest.post(listOf("boards", boardId, "lists"), json("name" to name), CreatedId.serializer())

    override suspend fun renameList(listId: String, name: String) {
        rest.patch(listOf("lists", listId), json("name" to name), JsonObject.serializer())
    }

    override suspend fun revokeToken() = rest.postIgnoring(listOf("token", "revoke"))

    override suspend fun apply(ops: List<SyncOp>) {
        convex.mutation("sync:apply", json("ops" to ops.map { it.toJson() }))
    }

    override suspend fun query(function: String, args: JsonObject) = convex.query(function, args)
    override suspend fun mutation(function: String, args: JsonObject) = convex.mutation(function, args)
    override suspend fun action(function: String, args: JsonObject) = convex.action(function, args)
}

@Suppress("unused")
private val stringSerializer = String.serializer()
