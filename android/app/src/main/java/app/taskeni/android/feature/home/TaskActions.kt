package app.taskeni.android.feature.home

import android.content.ClipData
import android.os.Build
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import app.taskeni.android.data.Change
import app.taskeni.android.data.TaskPatch
import app.taskeni.android.data.TaskRepository
import app.taskeni.android.data.UserMessages
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.PriorityOrder
import app.taskeni.android.designsystem.RowAction
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.priority
import app.taskeni.android.domain.DueText
import app.taskeni.android.network.ApiException
import app.taskeni.android.session.SessionStore
import kotlinx.coroutines.launch
import javax.inject.Inject

/**
 * The edits a task row offers on Home and My tasks (iOS TaskActions + AppState.toggleDone /
 * reschedule / setPriority): optimistic through [TaskRepository], a snackbar with Undo, errors as a
 * snackbar. View models call these from their scope.
 */
class TaskQuickActions @Inject constructor(
    private val tasks: TaskRepository,
    private val messages: UserMessages,
    private val session: SessionStore,
) {
    suspend fun setDone(taskId: String, done: Boolean) {
        try {
            tasks.setDone(taskId, done)
            if (done) messages.show("Marked done", "Undo") { safely { tasks.setDone(taskId, false) } }
        } catch (e: ApiException) {
            messages.error(e)
        }
    }

    /** Moves the due date to [to] (null removes it), with "Moved to tomorrow" and Undo. */
    suspend fun reschedule(taskId: String, from: String?, fromTime: String?, to: String?, today: String) {
        val patch = if (to == null) TaskPatch(dueDate = Change(null), dueTime = Change(null)) else TaskPatch(dueDate = Change(to))
        try {
            tasks.update(taskId, patch)
            messages.show(movedText(to, today), "Undo") {
                safely { tasks.update(taskId, TaskPatch(dueDate = Change(from), dueTime = if (to == null) Change(fromTime) else null)) }
            }
        } catch (e: ApiException) {
            messages.error(e)
        }
    }

    suspend fun setPriority(taskId: String, priority: String) {
        try {
            tasks.update(taskId, TaskPatch(priority = priority))
        } catch (e: ApiException) {
            messages.error(e)
        }
    }

    /** The web link to a task (`/b/<board>/t/<task>`). */
    fun link(boardId: String, ref: String): String = "${session.state.value.server.appUrl.trimEnd('/')}/b/$boardId/t/$ref"

    fun linkCopied() {
        // Android 13+ confirms clipboard writes itself; a second message would repeat it.
        if (Build.VERSION.SDK_INT < 33) messages.show("Link copied")
    }

    private suspend fun safely(block: suspend () -> Unit) {
        try { block() } catch (e: ApiException) { messages.error(e) }
    }

    companion object {
        fun movedText(to: String?, today: String): String {
            if (to == null) return "Due date removed"
            val label = DueText.label(to, today)
            val lower = if (label == "Today" || label == "Tomorrow" || label == "Yesterday") label.lowercase() else label
            return "Moved to $lower"
        }
    }
}

/** What a screen does when a row's menu or swipe is used. Stateless content takes one of these. */
@Stable
class TaskCommands(
    val open: (WorkTask) -> Unit = {},
    val setDone: (WorkTask, Boolean) -> Unit = { _, _ -> },
    /** New due date (null removes it). */
    val reschedule: (WorkTask, String?) -> Unit = { _, _ -> },
    val setPriority: (WorkTask, String) -> Unit = { _, _ -> },
    val openBoard: (WorkTask) -> Unit = {},
    /** Copies the task's link (the screen supplies the URL and clipboard). */
    val copyLink: (WorkTask) -> Unit = {},
)

/** A row's long-press / right-click menu and TalkBack actions (iOS TaskMenuItems). */
fun taskMenu(task: WorkTask, today: String, commands: TaskCommands, askPriority: (WorkTask) -> Unit): List<RowAction> = buildList {
    add(RowAction("Open", "arrow-up-right") { commands.open(task) })
    add(RowAction(if (task.row.done) "Mark not done" else "Mark done", if (task.row.done) "rotate-ccw" else "circle-check") { commands.setDone(task, !task.row.done) })
    if (task.row.dueDate != today) add(RowAction("Today", "calendar") { commands.reschedule(task, today) })
    add(RowAction("Tomorrow", "calendar") { commands.reschedule(task, DueText.add(1, today)) })
    add(RowAction("Next week", "calendar-days") { commands.reschedule(task, DueText.nextWeek(today)) })
    if (task.row.dueDate != null) add(RowAction("Remove due date", "x", destructive = true) { commands.reschedule(task, null) })
    add(RowAction("Priority…", "flag") { askPriority(task) })
    if (task.boardId.isNotEmpty()) add(RowAction("Open ${task.board.ifEmpty { "board" }}", "columns-3") { commands.openBoard(task) })
    add(RowAction("Copy link", "link") { commands.copyLink(task) })
}

/** Copies [url] to the clipboard from a composable. */
@Composable
fun rememberCopyLink(onCopied: () -> Unit): (String) -> Unit {
    val clipboard = LocalClipboard.current
    val scope = rememberCoroutineScope()
    return { url ->
        scope.launch {
            clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("Task link", url)))
            onCopied()
        }
    }
}

/** Picks a task's priority (the row menu's "Priority…"). */
@Composable
fun PriorityDialog(task: WorkTask, onPick: (String) -> Unit, onDismiss: () -> Unit) {
    val colors = TaskeniTheme.colors
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Priority") },
        text = {
            Column(Modifier.selectableGroup()) {
                Text(task.row.title, style = MaterialTheme.typography.bodyMedium, color = colors.secondary, maxLines = 2, modifier = Modifier.padding(bottom = 8.dp))
                PriorityOrder.forEach { p ->
                    val look = colors.priority(p)
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .selectable(selected = task.row.priority == p, role = Role.RadioButton, onClick = { onPick(p) }),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.Start,
                    ) {
                        RadioButton(selected = task.row.priority == p, onClick = null)
                        Spacer(Modifier.width(12.dp))
                        LucideIcon("flag", null, tint = look.dot, size = 18.dp)
                        Spacer(Modifier.width(8.dp))
                        Text(look.label, style = MaterialTheme.typography.bodyLarge, color = colors.ink)
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}
