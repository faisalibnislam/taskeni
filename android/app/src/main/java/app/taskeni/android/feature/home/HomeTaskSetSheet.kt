package app.taskeni.android.feature.home

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.SectionHeader
import app.taskeni.android.designsystem.TaskRow
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.domain.DueText

/**
 * The tasks behind a Home card (a glance well, a day of the week, Done lately): a summary, "By board"
 * when there's more than one board, a search field for long lists, and rows that open the task.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun HomeTaskSetSheet(set: TaskSetUi, today: String, commands: TaskCommands, onAskPriority: (WorkTask) -> Unit, onDismiss: () -> Unit) {
    val sheet = rememberModalBottomSheetState()
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheet, containerColor = TaskeniTheme.colors.surface) {
        TaskSetContent(set, today, commands, onAskPriority, onOpened = onDismiss)
    }
}

@Composable
internal fun TaskSetContent(set: TaskSetUi, today: String, commands: TaskCommands, onAskPriority: (WorkTask) -> Unit, onOpened: () -> Unit) {
    val colors = TaskeniTheme.colors
    var query by rememberSaveable { mutableStateOf("") }
    var byBoard by rememberSaveable { mutableStateOf(false) }
    val motion = rememberItemMotion()
    val shown = remember(set.tasks, query) { set.tasks.filter { TaskSets.matches(it, query) } }
    val groups = remember(shown, byBoard) {
        if (byBoard && set.boards > 1) shown.groupBy { it.board }.toSortedMap(String.CASE_INSENSITIVE_ORDER).toList() else listOf("" to shown)
    }
    val open = remember(commands, onOpened) {
        TaskCommands(
            open = { onOpened(); commands.open(it) },
            setDone = commands.setDone, reschedule = commands.reschedule, setPriority = commands.setPriority,
            openBoard = { onOpened(); commands.openBoard(it) }, copyLink = commands.copyLink,
        )
    }
    Column(Modifier.fillMaxWidth().navigationBarsPadding()) {
        Column(Modifier.padding(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(set.title, style = MaterialTheme.typography.titleLarge, color = colors.ink, modifier = Modifier.semantics { heading() })
            Text(set.summary, style = MaterialTheme.typography.bodyMedium, color = colors.secondary)
        }
        if (set.boards > 1) {
            SegmentToggle(listOf("All tasks", "By board"), if (byBoard) 1 else 0, { byBoard = it == 1 }, Modifier.padding(horizontal = 24.dp, vertical = 12.dp))
        }
        if (set.tasks.size > 6) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text("Search these tasks") },
                leadingIcon = { LucideIcon("search", null, size = 20.dp) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 4.dp),
            )
        }
        LazyColumn(contentPadding = PaddingValues(bottom = 24.dp)) {
            if (shown.isEmpty()) {
                item(key = "empty") {
                    Text(
                        if (query.isEmpty()) "No tasks here." else "No task matches “$query”.",
                        style = MaterialTheme.typography.bodyMedium, color = colors.secondary,
                        modifier = Modifier.padding(24.dp),
                    )
                }
            }
            groups.forEach { (board, tasks) ->
                if (board.isNotEmpty()) item(key = "h-$board", contentType = "header") { SectionHeader(board) }
                items(tasks, key = { it.id }, contentType = { "task" }) { t ->
                    val actions = remember(t, today, open) { taskMenu(t, today, open, onAskPriority) }
                    TaskRow(
                        t.row, today,
                        onClick = { open.open(t) },
                        onToggleDone = { open.setDone(t, it) },
                        onTomorrow = { open.reschedule(t, DueText.add(1, today)) },
                        actions = actions,
                        modifier = Modifier.animateItem(fadeInSpec = motion.fade, placementSpec = motion.place, fadeOutSpec = motion.fade).handCursor(),
                    )
                }
            }
        }
    }
}
