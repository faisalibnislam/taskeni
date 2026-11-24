package app.taskeni.android.feature.task

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TimePickerDialog
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.Avatar
import app.taskeni.android.feature.board.Tip
import app.taskeni.android.feature.board.handCursor
import app.taskeni.android.designsystem.LabelChip
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.domain.DueText
import app.taskeni.android.model.Person
import app.taskeni.android.model.TaskDetail
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset

/** Shows the picker or dialog [sheet] names. */
@Composable
internal fun TaskSheets(sheet: TaskSheet?, state: TaskUiState, d: TaskDetail, actions: TaskActions, onClose: () -> Unit, onSheet: (TaskSheet) -> Unit) {
    when (sheet) {
        null -> Unit
        TaskSheet.People -> PeopleSheet(state.people.ifEmpty { d.people }, d.people.map { it.id }.toSet(), actions::setAssignees, onClose)
        TaskSheet.Labels -> LabelsSheet(state, d, actions, onClose)
        TaskSheet.Due -> DateDialog("Due date", d.dueDate ?: state.today, hasValue = d.dueDate != null, onClose = onClose,
            onClear = { actions.setDue(null, null) }) { day -> actions.setDue(day, d.dueTime) }
        TaskSheet.DueTime -> TimeDialog("Due time", d.dueTime, onClose = onClose, onClear = if (d.dueTime != null) ({ actions.setDue(d.dueDate, null) }) else null) { t ->
            actions.setDue(d.dueDate ?: state.today, t)
        }
        TaskSheet.Start -> DateDialog("Start date", d.startDate ?: state.today, hasValue = d.startDate != null, onClose = onClose,
            onClear = { actions.setStart(null) }) { day -> actions.setStart(day) }
        TaskSheet.Description -> DescriptionEditor(d.description, onSave = actions::setDescription, onClose = onClose)
        TaskSheet.Move -> MoveSheet(state, d, actions, onClose)
        TaskSheet.Remind -> RemindSheet(state, actions, onPick = { onSheet(TaskSheet.RemindPick) }, onClose = onClose)
        TaskSheet.RemindPick -> RemindPicker(actions, onClose)
        TaskSheet.Log -> DurationDialog(
            title = "Log time", initial = "", confirm = "Log time",
            help = "Such as 45m, 1h 30m or 1.5h. A plain number is minutes.", onClose = onClose,
        ) { actions.logTime(it) }
        TaskSheet.Estimate -> DurationDialog(
            title = "Estimate", initial = d.estimateMinutes?.takeIf { it > 0 }?.let(TimeText::format).orEmpty(), confirm = "Save estimate",
            help = "Such as 2h or 1h 30m. Leave it empty to remove the estimate.", onClose = onClose,
        ) { actions.setEstimate(it); true }
    }
}

// ---- People and labels ----

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PeopleSheet(people: List<Person>, selected: Set<String>, onSave: (Set<String>) -> Unit, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    var picked by rememberSaveable { mutableStateOf(selected.toList()) }
    var query by rememberSaveable { mutableStateOf("") }
    val shown = remember(people, query) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) people else people.filter { it.name.lowercase().contains(q) || it.email?.lowercase()?.contains(q) == true }
    }
    ModalBottomSheet(onDismissRequest = onClose, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = colors.surface) {
        SheetTitle("Assignees")
        OutlinedTextField(
            value = query, onValueChange = { query = it },
            placeholder = { Text("Search people") },
            leadingIcon = { LucideIcon("search", null, size = 20.dp) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
            shape = RoundedCornerShape(16.dp),
        )
        if (shown.isEmpty()) {
            Text("No one matches", style = MaterialTheme.typography.bodyLarge, color = colors.secondary, modifier = Modifier.padding(24.dp))
        }
        LazyColumn(Modifier.fillMaxWidth(), contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp)) {
            items(shown, key = { it.id }) { p ->
                val on = p.id in picked
                ListItem(
                    headlineContent = { Text(p.name) },
                    supportingContent = p.email?.let { { Text(it) } },
                    leadingContent = { Avatar(p, size = 36.dp) },
                    trailingContent = { Checkbox(checked = on, onCheckedChange = null, colors = CheckboxDefaults.colors(checkedColor = colors.accent)) },
                    colors = ListItemDefaults.colors(containerColor = colors.surface),
                    modifier = Modifier.clickable(role = Role.Checkbox) {
                        picked = if (on) picked - p.id else picked + p.id
                        onSave(picked.toSet())
                    },
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LabelsSheet(state: TaskUiState, d: TaskDetail, actions: TaskActions, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    val all = remember(state.labels, d.labelTags) { (state.labels + d.labelTags).distinctBy { it.id.ifEmpty { it.name } } }
    var picked by rememberSaveable { mutableStateOf(d.labelTags.map { it.id.ifEmpty { it.name } }) }
    ModalBottomSheet(onDismissRequest = onClose, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = colors.surface) {
        SheetTitle("Labels")
        if (all.isEmpty()) {
            Text("This board has no labels yet. Add them in the board's settings on the web.", style = MaterialTheme.typography.bodyLarge,
                color = colors.secondary, modifier = Modifier.padding(24.dp))
        }
        LazyColumn(Modifier.fillMaxWidth(), contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp)) {
            items(all, key = { it.id.ifEmpty { it.name } }) { l ->
                val id = l.id.ifEmpty { l.name }
                val on = id in picked
                ListItem(
                    headlineContent = { LabelChip(l) },
                    leadingContent = { Checkbox(checked = on, onCheckedChange = null, colors = CheckboxDefaults.colors(checkedColor = colors.accent)) },
                    colors = ListItemDefaults.colors(containerColor = colors.surface),
                    modifier = Modifier
                        .clickable(role = Role.Checkbox) {
                            picked = if (on) picked - id else picked + id
                            actions.setLabels(picked.toSet())
                        }
                        .semantics { contentDescription = l.name },
                )
            }
        }
    }
}

@Composable
private fun SheetTitle(title: String) {
    Text(
        title,
        style = MaterialTheme.typography.titleLarge,
        color = TaskeniTheme.colors.ink,
        modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 8.dp).semantics { heading() },
    )
}

// ---- Move ----

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MoveSheet(state: TaskUiState, d: TaskDetail, actions: TaskActions, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    ModalBottomSheet(onDismissRequest = onClose, containerColor = colors.surface) {
        SheetTitle("Move to list")
        LazyColumn(contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp)) {
            items(state.lists, key = { it.id }) { l ->
                val current = l.id == d.listId
                ListItem(
                    headlineContent = { Text(l.name) },
                    supportingContent = if (l.id == state.completionListId) ({ Text("Moving a task here completes it") }) else null,
                    leadingContent = { LucideIcon(if (l.id == state.completionListId) "circle-check" else "columns-3", null, tint = colors.secondary, size = 20.dp) },
                    trailingContent = if (current) ({ LucideIcon("check", "Current list", tint = colors.accent, size = 20.dp) }) else null,
                    colors = ListItemDefaults.colors(containerColor = colors.surface),
                    modifier = Modifier.clickable(enabled = !current, role = Role.Button) { onClose(); actions.moveTo(l) },
                )
            }
        }
    }
}

// ---- Dates and times ----

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DateDialog(title: String, initial: String, hasValue: Boolean, onClose: () -> Unit, onClear: () -> Unit, onPick: (String) -> Unit) {
    val picker = rememberDatePickerState(initialSelectedDateMillis = DueText.pickerMillis(initial))
    DatePickerDialog(
        onDismissRequest = onClose,
        confirmButton = {
            TextButton(onClick = { picker.selectedDateMillis?.let { onPick(DueText.day(it)) }; onClose() }, enabled = picker.selectedDateMillis != null) { Text("Save") }
        },
        dismissButton = {
            Row {
                if (hasValue) TextButton(onClick = { onClear(); onClose() }) { Text("Clear") }
                TextButton(onClick = onClose) { Text("Cancel") }
            }
        },
    ) {
        DatePicker(state = picker, title = { Text(title, modifier = Modifier.padding(start = 24.dp, top = 16.dp)) })
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TimeDialog(title: String, initial: String?, onClose: () -> Unit, onClear: (() -> Unit)?, onPick: (String) -> Unit) {
    val context = LocalContext.current
    val start = initial?.let { runCatching { LocalTime.parse(it) }.getOrNull() } ?: LocalTime.of(9, 0)
    val picker = rememberTimePickerState(start.hour, start.minute, is24Hour = android.text.format.DateFormat.is24HourFormat(context))
    TimePickerDialog(
        onDismissRequest = onClose,
        title = { Text(title) },
        confirmButton = { TextButton(onClick = { onPick("%02d:%02d".format(picker.hour, picker.minute)); onClose() }) { Text("Save") } },
        dismissButton = {
            Row {
                if (onClear != null) TextButton(onClick = { onClear(); onClose() }) { Text("Remove time") }
                TextButton(onClick = onClose) { Text("Cancel") }
            }
        },
    ) {
        TimePicker(state = picker)
    }
}

// ---- Reminder ----

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun RemindSheet(state: TaskUiState, actions: TaskActions, onPick: () -> Unit, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    val presets = remember { ReminderPresets.quick() }
    val context = LocalContext.current
    ModalBottomSheet(onDismissRequest = onClose, containerColor = colors.surface) {
        SheetTitle(if (state.reminder == null) "Remind me" else "Change reminder")
        state.reminder?.let { r ->
            Text("Set for ${ReminderText.at(r.at.toLong())}", style = MaterialTheme.typography.bodyMedium, color = colors.secondary,
                modifier = Modifier.padding(horizontal = 24.dp, vertical = 4.dp))
        }
        Column(Modifier.padding(bottom = 24.dp)) {
            presets.forEach { p ->
                val time = remember(p.atMillis) { android.text.format.DateFormat.getTimeFormat(context).format(java.util.Date(p.atMillis)) }
                ListItem(
                    headlineContent = { Text(p.label) },
                    trailingContent = { Text(time, style = MaterialTheme.typography.bodyMedium, color = colors.secondary) },
                    leadingContent = { LucideIcon("alarm-clock", null, tint = colors.secondary, size = 20.dp) },
                    colors = ListItemDefaults.colors(containerColor = colors.surface),
                    modifier = Modifier.clickable(role = Role.Button) { onClose(); actions.remind(p.atMillis) },
                )
            }
            ListItem(
                headlineContent = { Text("Pick a date and time…") },
                leadingContent = { LucideIcon("calendar", null, tint = colors.secondary, size = 20.dp) },
                colors = ListItemDefaults.colors(containerColor = colors.surface),
                modifier = Modifier.clickable(role = Role.Button, onClick = onPick),
            )
            if (state.reminder != null) {
                HorizontalDivider(Modifier.padding(vertical = 4.dp), color = colors.separator)
                ListItem(
                    headlineContent = { Text("Cancel reminder", color = colors.danger) },
                    leadingContent = { LucideIcon("x", null, tint = colors.danger, size = 20.dp) },
                    colors = ListItemDefaults.colors(containerColor = colors.surface),
                    modifier = Modifier.clickable(role = Role.Button) { onClose(); actions.cancelReminder() },
                )
            }
        }
    }
}

/** A date, then a time, for "Pick a date and time…". Past days can't be picked. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun RemindPicker(actions: TaskActions, onClose: () -> Unit) {
    val zone = ZoneId.systemDefault()
    var day by rememberSaveable { mutableStateOf<String?>(null) }
    val today = remember { LocalDate.now(zone) }
    if (day == null) {
        val picker = rememberDatePickerState(
            initialSelectedDateMillis = today.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean =
                    !Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate().isBefore(today)
            },
        )
        DatePickerDialog(
            onDismissRequest = onClose,
            confirmButton = { TextButton(onClick = { day = picker.selectedDateMillis?.let(DueText::day) }, enabled = picker.selectedDateMillis != null) { Text("Next") } },
            dismissButton = { TextButton(onClick = onClose) { Text("Cancel") } },
        ) {
            DatePicker(state = picker, title = { Text("Remind me", modifier = Modifier.padding(start = 24.dp, top = 16.dp)) })
        }
    } else {
        TimeDialog("Remind me at", null, onClose = onClose, onClear = null) { hhmm ->
            val at = LocalDate.parse(day).atTime(LocalTime.parse(hhmm)).atZone(zone).toInstant().toEpochMilli()
            actions.remind(at)
        }
    }
}

// ---- Text editors ----

/** The description editor (iOS `DescriptionEditorSheet`): Save when changed, a guard before losing edits. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DescriptionEditor(initial: String, onSave: (String) -> Unit, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    var text by rememberSaveable { mutableStateOf(initial) }
    var discarding by rememberSaveable { mutableStateOf(false) }
    val dirty = text != initial
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true, confirmValueChange = { v ->
        if (v == androidx.compose.material3.SheetValue.Hidden && text != initial) { discarding = true; false } else true
    })
    fun save() { onSave(text); onClose() }
    ModalBottomSheet(onDismissRequest = { if (dirty) discarding = true else onClose() }, sheetState = sheet, containerColor = colors.surface) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = { if (dirty) discarding = true else onClose() }) { Text("Cancel") }
            Text("Description", style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f).semantics { heading() },
                textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            TextButton(onClick = ::save, enabled = dirty) { Text("Save") }
        }
        OutlinedTextField(
            value = text,
            onValueChange = { text = it },
            placeholder = { Text("What does done look like?") },
            minLines = 6,
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .heightIn(min = 160.dp)
                .focusRequester(focus)
                .onPreviewKeyEvent { e ->
                    if (e.type == KeyEventType.KeyDown && e.key == Key.Enter && (e.isCtrlPressed || e.isMetaPressed)) { if (dirty) save() else onClose(); true } else false
                },
            shape = RoundedCornerShape(16.dp),
        )
        Text(
            "Markdown works: **bold**, *italic*, `code`, lines starting with - for a list and - [ ] for a box.",
            style = MaterialTheme.typography.bodySmall, color = colors.secondary,
            modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 8.dp, bottom = 24.dp),
        )
    }
    if (discarding) {
        AlertDialog(
            onDismissRequest = { discarding = false },
            title = { Text("Discard your changes to the description?") },
            confirmButton = { TextButton(onClick = { discarding = false; onClose() }) { Text("Discard changes", color = colors.danger) } },
            dismissButton = { TextButton(onClick = { discarding = false }) { Text("Keep editing") } },
        )
    }
}

/** One duration field (iOS `DurationSheet`). [onConfirm] returns false to keep the dialog open. */
@Composable
private fun DurationDialog(title: String, initial: String, confirm: String, help: String, onClose: () -> Unit, onConfirm: (String) -> Boolean) {
    var text by rememberSaveable { mutableStateOf(initial) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    fun done() { if (onConfirm(text)) onClose() }
    AlertDialog(
        onDismissRequest = onClose,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    placeholder = { Text("1h 30m") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Text, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { done() }),
                    modifier = Modifier.fillMaxWidth().focusRequester(focus).semantics { contentDescription = if (title == "Estimate") "Estimate" else "Time to log" },
                )
                Text(help, style = MaterialTheme.typography.bodySmall, color = TaskeniTheme.colors.secondary)
            }
        },
        confirmButton = { TextButton(onClick = ::done) { Text(confirm) } },
        dismissButton = { TextButton(onClick = onClose) { Text("Cancel") } },
    )
}

// ---- Comment composer ----

/** Who an "@na" being typed at the cursor could mean, from the board's people. */
internal fun mentionQuery(value: TextFieldValue): String? {
    val upTo = value.text.substring(0, value.selection.start.coerceIn(0, value.text.length))
    val m = Regex("""(?:^|\s)@([\p{L}\p{N}._-]*)$""").find(upTo) ?: return null
    return m.groupValues[1]
}

internal fun mentionMatches(people: List<Person>, query: String, myId: String?): List<Person> {
    val q = query.lowercase()
    return people.filter { it.id != myId }
        .filter { p -> q.isEmpty() || p.name.lowercase().split(' ').any { it.startsWith(q) } || p.name.lowercase().startsWith(q) }
        .take(6)
}

/** Replaces the "@na" before the cursor with "@FirstName ". */
internal fun insertMention(value: TextFieldValue, person: Person): TextFieldValue {
    val cursor = value.selection.start.coerceIn(0, value.text.length)
    val at = value.text.lastIndexOf('@', cursor - 1)
    if (at < 0) return value
    val name = "@" + person.name.substringBefore(' ') + " "
    val text = value.text.substring(0, at) + name + value.text.substring(cursor)
    return TextFieldValue(text, TextRange(at + name.length))
}

@Composable
internal fun CommentComposer(state: TaskUiState, actions: TaskActions) {
    val colors = TaskeniTheme.colors
    var value by rememberSaveable(stateSaver = TextFieldValue.Saver) { mutableStateOf(TextFieldValue("")) }
    val query = remember(value) { mentionQuery(value) }
    val matches = remember(query, state.people, state.myId) { query?.let { mentionMatches(state.people, it, state.myId) }.orEmpty() }
    fun send() {
        val body = value.text
        if (body.isBlank()) return
        value = TextFieldValue("")
        actions.sendComment(body) { failed -> if (value.text.isEmpty()) value = TextFieldValue(failed, TextRange(failed.length)) }
    }
    Surface(color = MaterialTheme.colorScheme.surfaceContainer, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.imePadding().wrapContentWidth(Alignment.CenterHorizontally).widthIn(max = 760.dp)) {
            if (matches.isNotEmpty()) {
                Row(
                    Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    matches.forEach { p ->
                        AssistChip(
                            onClick = { value = insertMention(value, p) },
                            label = { Text(p.name) },
                            leadingIcon = { Avatar(p, size = 20.dp) },
                            modifier = Modifier.semantics { contentDescription = "Mention ${p.name}" },
                        )
                    }
                }
            }
            Row(Modifier.fillMaxWidth().padding(start = 12.dp, end = 8.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.Bottom) {
                TextField(
                    value = value,
                    onValueChange = { value = it },
                    placeholder = { Text("Add a comment…") },
                    maxLines = 6,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    shape = RoundedCornerShape(24.dp),
                    colors = TextFieldDefaults.colors(
                        focusedContainerColor = colors.surface, unfocusedContainerColor = colors.surface,
                        focusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                        unfocusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                    ),
                    modifier = Modifier
                        .weight(1f)
                        .onPreviewKeyEvent { e ->
                            if (e.type == KeyEventType.KeyDown && e.key == Key.Enter && (e.isCtrlPressed || e.isMetaPressed)) { send(); true } else false
                        }
                        .semantics { contentDescription = "Comment" },
                )
                Spacer(Modifier.width(8.dp))
                Tip("Send (Ctrl+Enter)") {
                FilledIconButton(
                    onClick = ::send,
                    enabled = value.text.isNotBlank(),
                    modifier = Modifier.padding(bottom = 4.dp).size(48.dp).handCursor(value.text.isNotBlank()),
                    colors = IconButtonDefaults.filledIconButtonColors(containerColor = colors.accent, contentColor = colors.onAccent),
                ) {
                    LucideIcon("send", "Send comment", size = 20.dp)
                }
                }
            }
        }
    }
}
