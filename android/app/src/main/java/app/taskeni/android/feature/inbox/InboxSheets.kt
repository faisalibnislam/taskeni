package app.taskeni.android.feature.inbox

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskeniTheme
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/** The Inbox's filters: unread only, kinds of update, a person and a board. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InboxFiltersSheet(
    filters: InboxFilters,
    people: List<InboxOption>,
    boards: List<InboxOption>,
    onChange: (InboxFilters) -> Unit,
    onDismiss: () -> Unit,
) {
    val colors = TaskeniTheme.colors
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = colors.surface) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp).navigationBarsPadding().padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Filters", style = MaterialTheme.typography.titleLarge, color = colors.ink, modifier = Modifier.weight(1f).semantics { heading() })
                if (filters.count > 0) TextButton(onClick = { onChange(InboxFilters()) }) { Text("Clear all") }
            }
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = Metrics.touch)
                    .toggleable(filters.unreadOnly, role = Role.Switch) { onChange(filters.copy(unreadOnly = it)) },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LucideIcon("eye", null, tint = colors.secondary, size = 20.dp)
                Spacer(Modifier.width(12.dp))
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
            Button(onClick = onDismiss, modifier = Modifier.fillMaxWidth().heightIn(min = Metrics.touch)) { Text("Done") }
        }
    }
}

@Composable
private fun Group(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = MaterialTheme.typography.titleSmall, color = TaskeniTheme.colors.secondary, modifier = Modifier.semantics { heading() })
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { content() }
    }
}

/**
 * Remind me at a chosen date and time: a date picker, then a time picker. The time must be in the
 * future ("Pick a time in the future.").
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RemindPicker(title: String, onPick: (Long) -> Unit, onDismiss: () -> Unit) {
    val zone = remember { ZoneId.systemDefault() }
    val start = remember { InboxModel.quickReminders(Instant.now(), zone).first() }
    val startDate = remember(start) { Instant.ofEpochMilli(start.atMillis).atZone(zone) }
    var day by rememberSaveable { mutableStateOf<Long?>(null) }
    val today = remember { LocalDate.now(zone) }
    if (day == null) {
        val dateState = rememberDatePickerState(
            initialSelectedDateMillis = startDate.toLocalDate().atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean =
                    !Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate().isBefore(today)
                override fun isSelectableYear(year: Int): Boolean = year >= today.year
            },
        )
        DatePickerDialog(
            onDismissRequest = onDismiss,
            confirmButton = { TextButton(onClick = { day = dateState.selectedDateMillis }, enabled = dateState.selectedDateMillis != null) { Text("Next") } },
            dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
        ) {
            DatePicker(dateState, title = { Text("Remind me: $title", Modifier.padding(start = 24.dp, end = 12.dp, top = 16.dp), maxLines = 2) })
        }
    } else {
        val is24 = android.text.format.DateFormat.is24HourFormat(LocalContext.current)
        val timeState = rememberTimePickerState(startDate.hour, startDate.minute, is24)
        val date = Instant.ofEpochMilli(day!!).atZone(ZoneOffset.UTC).toLocalDate()
        val at = date.atTime(timeState.hour, timeState.minute).atZone(zone).toInstant().toEpochMilli()
        val future = at > System.currentTimeMillis()
        AlertDialog(
            onDismissRequest = onDismiss,
            title = { Text("Remind me") },
            text = {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    TimePicker(timeState)
                    Text(
                        if (future) "The task comes back to the top of your Inbox then." else "Pick a time in the future.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = if (future) TaskeniTheme.colors.secondary else TaskeniTheme.colors.danger,
                    )
                }
            },
            confirmButton = { TextButton(onClick = { onPick(at); onDismiss() }, enabled = future) { Text("Set reminder") } },
            dismissButton = { TextButton(onClick = { day = null }) { Text("Back") } },
        )
    }
}

/** "Mark 24 updates as read?" / "Archive 30 cards?": asked only for big batches (over 20), as iOS. */
@Composable
fun ConfirmDialog(title: String, confirm: String, onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        confirmButton = { TextButton(onClick = { onConfirm(); onDismiss() }) { Text(confirm) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}
