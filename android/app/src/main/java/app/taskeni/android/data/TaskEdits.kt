package app.taskeni.android.data

import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardTask
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.MyHomeData
import app.taskeni.android.model.MyRow
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.model.TaskSummary

/**
 * Applies a [TaskPatch] to each shape a task appears in, so one edit shows everywhere at once
 * (Home, My work, a board, the task page, the Inbox). Pure functions; the repositories write the
 * results back to the cache.
 */
object TaskEdits {
    fun TaskSummary.applying(p: TaskPatch): TaskSummary = copy(
        title = p.title ?: title,
        dueDate = p.dueDate?.value.orKeep(p.dueDate, dueDate),
        dueTime = p.dueTime?.value.orKeep(p.dueTime, dueTime),
        priority = p.priority ?: priority,
        assignees = p.assignees?.map { it.name } ?: assignees,
        labels = p.labels?.map { it.name } ?: labels,
        labelTags = p.labels ?: labelTags,
        listId = p.listId ?: listId,
        list = p.listName ?: list,
        done = p.done ?: done,
    )

    fun BoardTask.applying(p: TaskPatch): BoardTask = copy(
        title = p.title ?: title,
        dueDate = p.dueDate?.value.orKeep(p.dueDate, dueDate),
        dueTime = p.dueTime?.value.orKeep(p.dueTime, dueTime),
        startDate = p.startDate?.value.orKeep(p.startDate, startDate),
        priority = p.priority ?: priority,
        assigneeIds = p.assignees?.map { it.id } ?: assigneeIds,
        labelIds = p.labels?.map { it.id } ?: labelIds,
        listId = p.listId ?: listId,
        done = p.done ?: done,
        completedAt = if (p.done == true && !done) System.currentTimeMillis().toDouble() else if (p.done == false) null else completedAt,
    )

    fun TaskDetail.applying(p: TaskPatch): TaskDetail = copy(
        title = p.title ?: title,
        description = p.description ?: description,
        dueDate = p.dueDate?.value.orKeep(p.dueDate, dueDate),
        dueTime = p.dueTime?.value.orKeep(p.dueTime, dueTime),
        startDate = p.startDate?.value.orKeep(p.startDate, startDate),
        priority = p.priority ?: priority,
        people = p.assignees ?: people,
        assignees = p.assignees?.map { it.name } ?: assignees,
        labels = p.labels?.map { it.name } ?: labels,
        labelTags = p.labels ?: labelTags,
        listId = p.listId ?: listId,
        list = p.listName ?: list,
        done = p.done ?: done,
    )

    fun MyRow.applying(p: TaskPatch): MyRow = copy(
        title = p.title ?: title,
        dueDate = p.dueDate?.value.orKeep(p.dueDate, dueDate),
        dueTime = p.dueTime?.value.orKeep(p.dueTime, dueTime),
        priority = p.priority ?: priority,
        assigneeIds = p.assignees?.map { it.id } ?: assigneeIds,
        list = p.listName ?: list,
        done = p.done ?: done,
        completedAt = if (p.done == true && !done) System.currentTimeMillis().toDouble() else if (p.done == false) null else completedAt,
    )

    fun HomeData.applying(id: String, p: TaskPatch): HomeData {
        fun List<TaskSummary>.edit() = map { if (it.id == id || it.key == id) it.applying(p) else it }
        return copy(overdue = overdue.edit(), dueToday = dueToday.edit(), upcoming = upcoming.edit(), later = later.edit())
    }

    fun MyHomeData.applying(id: String, p: TaskPatch): MyHomeData {
        fun List<MyRow>.edit() = map { if (it.id == id || it.key == id) it.applying(p) else it }
        return copy(
            week = week.map { d -> d.copy(tasks = d.tasks.edit()) },
            overdue = overdue.edit(),
            review = review.edit(),
            done = done.copy(tasks = done.tasks.edit()),
            blocking = blocking.map { b -> b.copy(task = if (b.task.id == id) b.task.applying(p) else b.task, waiting = b.waiting.edit()) },
        )
    }

    fun BoardDetail.applying(id: String, p: TaskPatch): BoardDetail =
        if (tasks.none { it.id == id || it.key == id }) this
        else copy(tasks = tasks.map { if (it.id == id || it.key == id) it.applying(p) else it })

    fun InboxPage.applying(id: String, p: TaskPatch): InboxPage = copy(items = items.map { item ->
        val t = item.task
        if (t == null || (t.id != id && t.key != id)) item
        else item.copy(task = t.copy(
            title = p.title ?: t.title,
            done = p.done ?: t.done,
            dueDate = p.dueDate?.value.orKeep(p.dueDate, t.dueDate),
            dueTime = p.dueTime?.value.orKeep(p.dueTime, t.dueTime),
            assignees = p.assignees ?: t.assignees,
            list = p.listName ?: t.list,
        ))
    })

    /** The server's answer replaces our guess for the fields it carries. */
    fun TaskSummary.asPatch(): TaskPatch = TaskPatch(
        title = title,
        dueDate = Change(dueDate),
        dueTime = Change(dueTime),
        priority = priority,
        listId = listId.ifEmpty { null },
        listName = list.ifEmpty { null },
        done = done,
    )

    /** Moves a task within a board's lists (to [index] in [toList], or the end), keeping `order` ascending. */
    fun BoardDetail.moving(taskId: String, toList: String, index: Int?): BoardDetail {
        val task = tasks.firstOrNull { it.id == taskId } ?: return this
        val target = tasks.filter { it.listId == toList && it.id != taskId && it.parentId == null }.sortedBy { it.order }
        val at = (index ?: target.size).coerceIn(0, target.size)
        val before = target.getOrNull(at - 1)?.order
        val after = target.getOrNull(at)?.order
        val order = when {
            before == null && after == null -> 1.0
            before == null -> after!! - 1.0
            after == null -> before + 1.0
            else -> (before + after) / 2.0
        }
        val completes = completionListId
        val done = when {
            completes == null -> task.done
            toList == completes -> true
            task.listId == completes -> false
            else -> task.done
        }
        val moved = task.copy(listId = toList, order = order, done = done)
        val listOrder = lists.withIndex().associate { it.value.id to it.index }
        return copy(tasks = (tasks.filter { it.id != taskId } + moved)
            .sortedWith(compareBy<BoardTask>({ listOrder[it.listId] ?: Int.MAX_VALUE }, { it.order })))
    }

    private fun <T> T?.orKeep(change: Change<*>?, keep: T?): T? = if (change == null) keep else this
}
