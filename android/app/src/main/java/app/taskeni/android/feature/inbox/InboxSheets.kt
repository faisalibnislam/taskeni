package app.taskeni.android.feature.inbox

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.DateThenTimeDialog
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.ModalButton
import app.taskeni.android.designsystem.TaskeniConfirmDialog
import app.taskeni.android.designsystem.TaskeniSheet
import app.taskeni.android.designsystem.TaskeniTheme
import java.time.Instant
import java.time.ZoneId

/** The Inbox's filters: unread only, kinds of update, a person and a board. They apply as they change. */
@Composable
fun InboxFiltersSheet(
    filters: InboxFilters,
    people: List<InboxOption>,
    boards: List<InboxOption>,
    onChange: (InboxFilters) -> Unit,
    onDismiss: () -> Unit,
) {
    val colors = TaskeniTheme.colors
    TaskeniSheet(
        onDismissRequest = onDismiss,
        title = "Filters",
        headerAction = if (filters.count > 0) ({ ModalButton("Clear all", onClick = { onChange(InboxFilters()) }) }) else null,
        actions = { ModalButton("Done", onClick = onDismiss) },
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = Metrics.touch)
                    .toggleable(filters.unreadOnly, role = Role.Switch) { onChange(filters.copy(unreadOnly = it)) },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LucideIcon("eye", null, tint = colors.secondary, size = 20.dp)
                Spacer(Modifier.width(16.dp))
                Text("Unread only", style = MaterialTheme.typography.bodyLarge, color = colors.ink, modifier = Modifier.weight(1f))
                Switch(checked = filters.unreadOnly, onCheckedChange = null)
            }
            Group("Kinds") {
                InboxKind.all.forEach { k ->
                    val on = k.value in filters.kinds
                    FilterChip(
                        selected = on,
                        onClick = { onChange(filters.copy(kinds = if (on) filters.kinds - k.value else filters.kinds + k.value)) },
                        label = { Text(k.label) },
                        leadingIcon = { LucideIcon(if (on) "check" else k.icon, null, size = 18.dp) },
                    )
                }
            }
            if (people.isNotEmpty()) {
                Group("From") {
                    FilterChip(selected = filters.person == null, onClick = { onChange(filters.copy(person = null)) }, label = { Text("Anyone") })
                    people.forEach { p ->
                        FilterChip(selected = filters.person == p.id, onClick = { onChange(filters.copy(person = if (filters.person == p.id) null else p.id)) }, label = { Text(p.name) })
                    }
                }
            }
            if (boards.isNotEmpty()) {
                Group("Board") {
                    FilterChip(selected = filters.board == null, onClick = { onChange(filters.copy(board = null)) }, label = { Text("All boards") })
                    boards.forEach { b ->
                        FilterChip(selected = filters.board == b.id, onClick = { onChange(filters.copy(board = if (filters.board == b.id) null else b.id)) }, label = { Text(b.name) })
                    }
                }
            }
        }
    }
}

/** A labelled group of chips: the label in labelLarge, secondary colour (a list section header). */
@Composable
private fun Group(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = MaterialTheme.typography.labelLarge, color = TaskeniTheme.colors.secondary, modifier = Modifier.semantics { heading() })
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { content() }
    }
}

/**
 * Remind me at a chosen date and time: a date picker, then a time picker. The time must be in the
 * future ("Pick a time in the future.").
 */
@Composable
fun RemindPicker(title: String, onPick: (Long) -> Unit, onDismiss: () -> Unit) {
    val start = remember { InboxModel.quickReminders(Instant.now(), ZoneId.systemDefault()).first().atMillis }
    DateThenTimeDialog(
        title = "Remind me",
        dateTitle = "Remind me: $title",
        initialMillis = start,
        hint = "The task comes back to the top of your Inbox then.",
        onPick = onPick,
        onDismiss = onDismiss,
    )
}

/** "Mark 24 updates as read?" / "Archive 30 cards?": asked only for big batches (over 20), as iOS. */
@Composable
fun ConfirmDialog(title: String, confirm: String, onConfirm: () -> Unit, onDismiss: () -> Unit, message: String? = null) {
    TaskeniConfirmDialog(title = title, message = message, confirm = confirm, onConfirm = onConfirm, onDismiss = onDismiss)
}
