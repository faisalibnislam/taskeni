package app.taskeni.android.designsystem

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.taskeni.android.domain.DueStatus
import app.taskeni.android.model.BoardTask
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.MyRow
import app.taskeni.android.model.Person
import app.taskeni.android.model.TaskSummary

/** What a task row shows, from any of the API's task shapes. */
@Immutable
data class TaskRowData(
    val id: String,
    val key: String,
    val title: String,
    val done: Boolean,
    val priority: String,
    val dueDate: String?,
    val dueTime: String?,
    /** The grey line: board, list or both. */
    val detail: String?,
    val labels: List<LabelTag> = emptyList(),
    val people: List<Person> = emptyList(),
    val checklist: Pair<Int, Int>? = null,
    val comments: Int = 0,
)

fun TaskSummary.toRow(showBoard: Boolean = true, people: List<Person> = emptyList()) = TaskRowData(
    id = id, key = key, title = title, done = done, priority = priority, dueDate = dueDate, dueTime = dueTime,
    detail = if (showBoard) listOf(key, board).filter { it.isNotEmpty() }.joinToString(" · ") else key,
    labels = labelTags, people = people,
)

fun MyRow.toRow() = TaskRowData(id, key, title, done, priority, dueDate, dueTime, listOf(key, board).filter { it.isNotEmpty() }.joinToString(" · "))

fun BoardTask.toRow(list: String?, labels: List<LabelTag>, people: List<Person>) = TaskRowData(
    id = id, key = key, title = title, done = done, priority = priority, dueDate = dueDate, dueTime = dueTime,
    detail = listOfNotNull(key, list).joinToString(" · "),
    labels = labelIds.mapNotNull { id -> labels.firstOrNull { it.id == id } },
    people = assigneeIds.mapNotNull { id -> people.firstOrNull { it.id == id } },
    checklist = if (checklistTotal > 0) checklistDone to checklistTotal else null,
)

/** One action in a row's long-press / right-click menu and in its TalkBack actions. */
@Immutable
data class RowAction(val label: String, val icon: String, val destructive: Boolean = false, val run: () -> Unit)

@Composable
fun DueStatus.Kind.tone(): DueTone = when (this) {
    DueStatus.Kind.OVERDUE -> DueTone.Overdue
    DueStatus.Kind.TODAY -> DueTone.Today
    DueStatus.Kind.TOMORROW, DueStatus.Kind.SOON -> DueTone.Soon
    DueStatus.Kind.DONE -> DueTone.Done
    else -> DueTone.Later
}

/**
 * A task in a list: completion check, name (Geist), detail line, due date, labels and people.
 * Swipe right to complete, left for "Tomorrow"; long-press or right-click for [actions]. TalkBack gets
 * every swipe and menu action as a custom action.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun TaskRow(
    task: TaskRowData,
    today: String,
    onClick: () -> Unit,
    onToggleDone: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    onTomorrow: (() -> Unit)? = null,
    actions: List<RowAction> = emptyList(),
    selected: Boolean = false,
) {
    val colors = TaskeniTheme.colors
    var menu by remember { mutableStateOf(false) }
    val due = remember(task.dueDate, task.dueTime, task.done, today) { DueStatus.of(task.dueDate, task.dueTime, task.done, today) }
    val swipe = rememberSwipeToDismissBoxState()

    LaunchedEffect(swipe.currentValue) {
        when (swipe.currentValue) {
            SwipeToDismissBoxValue.StartToEnd -> { onToggleDone(!task.done); swipe.snapTo(SwipeToDismissBoxValue.Settled) }
            SwipeToDismissBoxValue.EndToStart -> { onTomorrow?.invoke(); swipe.snapTo(SwipeToDismissBoxValue.Settled) }
            else -> Unit
        }
    }

    val a11yActions = remember(task.done, onToggleDone, onTomorrow, actions) {
        buildList {
            add(CustomAccessibilityAction(if (task.done) "Mark not done" else "Mark done") { onToggleDone(!task.done); true })
            if (onTomorrow != null) add(CustomAccessibilityAction("Due tomorrow") { onTomorrow(); true })
            actions.forEach { a -> add(CustomAccessibilityAction(a.label) { a.run(); true }) }
        }
    }
    // The right-click detector stays installed across recompositions (callers often pass a new list
    // each time); it reads the latest actions when the button goes down.
    val hasMenu by rememberUpdatedState(actions.isNotEmpty())

    SwipeToDismissBox(
        state = swipe,
        modifier = modifier,
        enableDismissFromEndToStart = onTomorrow != null,
        backgroundContent = {
            val (bg, icon, label, align) = when (swipe.dismissDirection) {
                SwipeToDismissBoxValue.StartToEnd -> Quad(colors.swipeDone, "check", if (task.done) "Not done" else "Done", Alignment.CenterStart)
                SwipeToDismissBoxValue.EndToStart -> Quad(colors.swipeLater, "calendar", "Tomorrow", Alignment.CenterEnd)
                else -> Quad(Color.Transparent, "check", "", Alignment.Center)
            }
            Box(Modifier.fillMaxSize().background(bg).padding(horizontal = 24.dp), contentAlignment = align) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    LucideIcon(icon, null, tint = Color.White, size = 20.dp)
                    Spacer(Modifier.width(8.dp))
                    Text(label, color = Color.White, style = MaterialTheme.typography.labelLarge)
                }
            }
        },
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .background(if (selected) MaterialTheme.colorScheme.secondaryContainer else colors.surface)
                .pointerInput(Unit) {
                    awaitPointerEventScope {
                        while (true) {
                            val e = awaitPointerEvent()
                            if (e.type == PointerEventType.Press && e.buttons.isSecondaryPressed && hasMenu) menu = true
                        }
                    }
                }
                // Keyboard: the Menu key or Shift+F10 opens the same menu as right-click.
                .onKeyEvent { e ->
                    val menuKey = e.key == Key.Menu || (e.key == Key.F10 && e.isShiftPressed)
                    if (e.type == KeyEventType.KeyDown && menuKey && hasMenu) { menu = true; true } else false
                }
                .combinedClickable(onClick = onClick,onLongClick = if (actions.isNotEmpty()) ({ menu = true }) else null)
                .heightIn(min = 56.dp)
                .padding(end = Metrics.gutter, top = 4.dp, bottom = 4.dp)
                .semantics { customActions = a11yActions },
            verticalAlignment = Alignment.Top,
        ) {
            CompletionCheck(task.done, onToggleDone, priority = task.priority, taskTitle = task.title)
            Column(Modifier.weight(1f).padding(top = 12.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    task.title,
                    style = TaskeniTheme.type.taskName,
                    color = if (task.done) colors.tertiary else colors.ink,
                    textDecoration = if (task.done) TextDecoration.LineThrough else null,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                )
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp), itemVerticalAlignment = Alignment.CenterVertically) {
                    if (due.kind != DueStatus.Kind.NONE) DueBadge(due.text, due.kind.tone())
                    PriorityFlag(task.priority)
                    task.checklist?.let { (d, t) ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            LucideIcon("square-check", null, tint = colors.tertiary, size = 13.dp)
                            Spacer(Modifier.width(3.dp))
                            Text("$d/$t", style = MaterialTheme.typography.labelMedium, color = colors.tertiary)
                        }
                    }
                    task.labels.take(3).forEach { LabelChip(it) }
                    task.detail?.let { Text(it, style = MaterialTheme.typography.labelMedium, color = colors.tertiary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                }
            }
            if (task.people.isNotEmpty()) {
                Spacer(Modifier.width(8.dp))
                AvatarStack(task.people, Modifier.padding(top = 14.dp), size = 22.dp)
            }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                actions.forEach { a ->
                    DropdownMenuItem(
                        text = { Text(a.label, color = if (a.destructive) colors.danger else colors.ink) },
                        leadingIcon = { LucideIcon(a.icon, null, tint = if (a.destructive) colors.danger else colors.secondary, size = 20.dp) },
                        onClick = { menu = false; a.run() },
                    )
                }
            }
        }
    }
}

private data class Quad(val bg: Color, val icon: String, val label: String, val align: Alignment)
