package app.taskeni.android.feature.quickadd

import app.taskeni.android.data.NewTask
import app.taskeni.android.data.userText
import app.taskeni.android.domain.DueText
import app.taskeni.android.domain.QuickAddPriority
import app.taskeni.android.domain.QuickAddService
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.network.ApiException
import app.taskeni.android.domain.NewTask as DraftTask

/** What became of a quick-add line. */
sealed interface QuickAddOutcome {
    data class Created(val task: TaskSummary, val note: String?) : QuickAddOutcome
    /** Offline (or the server is unreachable): kept on the device and sent later. */
    data object Queued : QuickAddOutcome
    data class Failed(val message: String) : QuickAddOutcome
}

/** The quick chips under the field: they override the date the line gives. */
enum class QuickDue(val label: String) {
    Today("Today"), Tomorrow("Tomorrow"), NextWeek("Next week");

    fun day(today: String): String = when (this) {
        Today -> today
        Tomorrow -> DueText.add(1, today)
        NextWeek -> DueText.nextWeek(today)
    }
}

/**
 * Quick add's create flow, as iOS `QuickAddService.create`: draft the body (people and labels
 * passed by name for the server to resolve), send it with a retry-safe client key, and when the
 * server refuses a person or label it doesn't know, send it once more "strict" (those words left in
 * the title) and say so. Pure: [send] does the network (`TaskRepository.create`, null = queued).
 */
object QuickAddCreator {
    /** The parser's body as the data layer's `NewTask` (they're separate types). */
    fun toData(t: DraftTask): NewTask = NewTask(
        board = t.board,
        title = t.title,
        list = t.list,
        description = t.description?.takeIf { it.isNotBlank() },
        assignees = t.assignees?.takeIf { it.isNotEmpty() },
        dueDate = t.dueDate,
        dueTime = t.dueTime,
        priority = t.priority?.takeIf { it != "none" },
        labels = t.labels?.takeIf { it.isNotEmpty() },
    )

    fun body(
        line: String,
        boardId: String,
        listId: String?,
        today: String,
        description: String? = null,
        due: String? = null,
        priority: QuickAddPriority? = null,
        strict: Boolean = false,
    ): Pair<NewTask, String?> {
        val draft = QuickAddService.draft(line.trim(), boardId, today, strict = strict, description = description, dueDate = due, priority = priority)
        val body = toData(draft.body.copy(list = listId))
        return body to (if (strict) null else QuickAddService.successNote(draft.parsed))
    }

    suspend fun create(
        line: String,
        boardId: String,
        listId: String?,
        today: String,
        clientKey: String,
        description: String? = null,
        due: String? = null,
        priority: QuickAddPriority? = null,
        send: suspend (NewTask, String) -> TaskSummary?,
    ): QuickAddOutcome {
        val (first, note) = body(line, boardId, listId, today, description, due, priority)
        QuickAddService.validate(DraftTask(board = boardId, title = first.title))?.let { return QuickAddOutcome.Failed(it) }
        return try {
            send(first, clientKey)?.let { QuickAddOutcome.Created(it, note) } ?: QuickAddOutcome.Queued
        } catch (e: ApiException) {
            val message = e.message.orEmpty()
            if (e !is ApiException.Rejected || !QuickAddService.shouldRetryStrict(400, message)) return QuickAddOutcome.Failed(e.userText())
            try {
                val (strict, _) = body(line, boardId, listId, today, description, due, priority, strict = true)
                send(strict, clientKey)?.let { QuickAddOutcome.Created(it, QuickAddService.strictRetryNote(message)) } ?: QuickAddOutcome.Queued
            } catch (e2: ApiException) {
                QuickAddOutcome.Failed(e2.userText())
            }
        }
    }
}
