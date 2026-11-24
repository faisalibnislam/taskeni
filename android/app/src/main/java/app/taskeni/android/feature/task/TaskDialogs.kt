package app.taskeni.android.feature.task

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.draw.clip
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
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.rememberDatePickerState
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
import app.taskeni.android.designsystem.DateThenTimeDialog
import app.taskeni.android.designsystem.ModalButton
import app.taskeni.android.designsystem.ModalSupportingText
import app.taskeni.android.designsystem.TaskeniConfirmDialog
import app.taskeni.android.designsystem.TaskeniDatePickerDialog
import app.taskeni.android.designsystem.TaskeniDialog
import app.taskeni.android.designsystem.rememberModalFocus
import app.taskeni.android.designsystem.TaskeniSheet
import app.taskeni.android.designsystem.TaskeniTimePickerDialog
import app.taskeni.android.designsystem.modalContainer
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.domain.DueText
import app.taskeni.android.model.Person
import app.taskeni.android.model.TaskDetail
import java.time.LocalTime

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

/** List rows in a sheet: 8dp here plus the row's own 16dp lines them up with the 24dp title. */
private val sheetRows = PaddingValues(start = 8.dp, end = 8.dp, bottom = 8.dp)
private val rowShape = RoundedCornerShape(16.dp)

// ---- People and labels ----

@Composable
private fun PeopleSheet(people: List<Person>, selected: Set<String>, onSave: (Set<String>) -> Unit, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    var picked by rememberSaveable { mutableStateOf(selected.toList()) }
    var query by rememberSaveable { mutableStateOf("") }
    val shown = remember(people, query) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) people else people.filter { it.name.lowercase().contains(q) || it.email?.lowercase()?.contains(q) == true }
    }
    TaskeniSheet(
        onDismissRequest = onClose,
        title = "Assignees",
        actions = { ModalButton("Done", onClick = onClose) },
    ) {
        OutlinedTextField(
            value = query, onValueChange = { query = it },
            placeholder = { Text("Search people") },
            leadingIcon = { LucideIcon("search", null, size = 20.dp) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, bottom = 8.dp),
        )
        if (shown.isEmpty()) {
            ModalSupportingText("No one matches", Modifier.padding(horizontal = 24.dp, vertical = 8.dp))
        }
        LazyColumn(Modifier.fillMaxWidth(), contentPadding = sheetRows) {
            items(shown, key = { it.id }) { p ->
                val on = p.id in picked
                ListItem(
                    headlineContent = { Text(p.name) },
                    supportingContent = p.email?.let { { Text(it) } },
                    leadingContent = { Avatar(p, size = 36.dp) },
                    trailingContent = { Checkbox(checked = on, onCheckedChange = null, colors = CheckboxDefaults.colors(checkedColor = colors.accent)) },
                    colors = ListItemDefaults.colors(containerColor = modalContainer),
                    modifier = Modifier.clip(rowShape).clickable(role = Role.Checkbox) {
                        picked = if (on) picked - p.id else picked + p.id
                        onSave(picked.toSet())
                    },
                )
            }
        }
    }
}

@Composable
private fun LabelsSheet(state: TaskUiState, d: TaskDetail, actions: TaskActions, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    val all = remember(state.labels, d.labelTags) { (state.labels + d.labelTags).distinctBy { it.id.ifEmpty { it.name } } }
    var picked by rememberSaveable { mutableStateOf(d.labelTags.map { it.id.ifEmpty { it.name } }) }
    TaskeniSheet(
        onDismissRequest = onClose,
        title = "Labels",
        supportingText = if (all.isEmpty()) "This board has no labels yet. Add them in the board's settings on the web." else null,
        actions = { ModalButton("Done", onClick = onClose) },
    ) {
        LazyColumn(Modifier.fillMaxWidth(), contentPadding = sheetRows) {
            items(all, key = { it.id.ifEmpty { it.name } }) { l ->
                val id = l.id.ifEmpty { l.name }
                val on = id in picked
                ListItem(
                    headlineContent = { LabelChip(l) },
                    leadingContent = { Checkbox(checked = on, onCheckedChange = null, colors = CheckboxDefaults.colors(checkedColor = colors.accent)) },
                    colors = ListItemDefaults.colors(containerColor = modalContainer),
                    modifier = Modifier
                        .clip(rowShape)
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

// ---- Move ----

@Composable
private fun MoveSheet(state: TaskUiState, d: TaskDetail, actions: TaskActions, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    TaskeniSheet(
        onDismissRequest = onClose,
        title = "Move to list",
        actions = { ModalButton("Cancel", onClick = onClose) },
    ) {
        LazyColumn(Modifier.fillMaxWidth(), contentPadding = sheetRows) {
            items(state.lists, key = { it.id }) { l ->
                val current = l.id == d.listId
                ListItem(
                    headlineContent = { Text(l.name) },
                    supportingContent = if (l.id == state.completionListId) ({ Text("Moving a task here completes it") }) else null,
                    leadingContent = { LucideIcon(if (l.id == state.completionListId) "circle-check" else "columns-3", null, tint = colors.secondary, size = 20.dp) },
                    trailingContent = if (current) ({ LucideIcon("check", "Current list", tint = colors.accent, size = 20.dp) }) else null,
                    colors = ListItemDefaults.colors(containerColor = modalContainer),
                    modifier = Modifier.clip(rowShape).clickable(enabled = !current, role = Role.Button) { onClose(); actions.moveTo(l) },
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
    TaskeniDatePickerDialog(
        title = title,
        state = picker,
        onDismiss = onClose,
        onConfirm = { picker.selectedDateMillis?.let { onPick(DueText.day(it)) }; onClose() },
        extra = if (hasValue) "Clear" to { onClear(); onClose() } else null,
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TimeDialog(title: String, initial: String?, onClose: () -> Unit, onClear: (() -> Unit)?, onPick: (String) -> Unit) {
    val context = LocalContext.current
    val start = initial?.let { runCatching { LocalTime.parse(it) }.getOrNull() } ?: LocalTime.of(9, 0)
    val picker = rememberTimePickerState(start.hour, start.minute, is24Hour = android.text.format.DateFormat.is24HourFormat(context))
    TaskeniTimePickerDialog(
        title = title,
        state = picker,
        onDismiss = onClose,
        onConfirm = { onPick("%02d:%02d".format(picker.hour, picker.minute)); onClose() },
        extra = onClear?.let { clear -> "Remove time" to { clear(); onClose() } },
    )
}

// ---- Reminder ----

@Composable
private fun RemindSheet(state: TaskUiState, actions: TaskActions, onPick: () -> Unit, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    val presets = remember { ReminderPresets.quick() }
    val context = LocalContext.current
    TaskeniSheet(
        onDismissRequest = onClose,
        title = if (state.reminder == null) "Remind me" else "Change reminder",
        supportingText = state.reminder?.let { r -> "Set for ${ReminderText.at(r.at.toLong())}" },
        actions = { ModalButton("Close", onClick = onClose) },
    ) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(sheetRows)) {
            presets.forEach { p ->
                val time = remember(p.atMillis) { android.text.format.DateFormat.getTimeFormat(context).format(java.util.Date(p.atMillis)) }
                ListItem(
                    headlineContent = { Text(p.label) },
                    trailingContent = { Text(time, style = MaterialTheme.typography.bodyMedium, color = colors.secondary) },
                    leadingContent = { LucideIcon("alarm-clock", null, tint = colors.secondary, size = 20.dp) },
                    colors = ListItemDefaults.colors(containerColor = modalContainer),
                    modifier = Modifier.clip(rowShape).clickable(role = Role.Button) { onClose(); actions.remind(p.atMillis) },
                )
            }
            ListItem(
                headlineContent = { Text("Pick a date and time…") },
                leadingContent = { LucideIcon("calendar", null, tint = colors.secondary, size = 20.dp) },
                colors = ListItemDefaults.colors(containerColor = modalContainer),
                modifier = Modifier.clip(rowShape).clickable(role = Role.Button, onClick = onPick),
            )
            if (state.reminder != null) {
                HorizontalDivider(Modifier.padding(vertical = 4.dp, horizontal = 16.dp), color = colors.separator)
                ListItem(
                    headlineContent = { Text("Cancel reminder", color = colors.danger) },
                    leadingContent = { LucideIcon("x", null, tint = colors.danger, size = 20.dp) },
                    colors = ListItemDefaults.colors(containerColor = modalContainer),
                    modifier = Modifier.clip(rowShape).clickable(role = Role.Button) { onClose(); actions.cancelReminder() },
                )
            }
        }
    }
}

/** A date, then a time, for "Pick a date and time…". Past days and times can't be picked. */
@Composable
private fun RemindPicker(actions: TaskActions, onClose: () -> Unit) {
    val start = remember { ReminderPresets.quick().firstOrNull()?.atMillis ?: (System.currentTimeMillis() + 3_600_000L) }
    DateThenTimeDialog(title = "Remind me", initialMillis = start, onPick = { actions.remind(it) }, onDismiss = onClose)
}

// ---- Text editors ----

/** The description editor (iOS `DescriptionEditorSheet`): Save when changed, a guard before losing edits. */
@Composable
private fun DescriptionEditor(initial: String, onSave: (String) -> Unit, onClose: () -> Unit) {
    val colors = TaskeniTheme.colors
    var text by rememberSaveable { mutableStateOf(initial) }
    var discarding by rememberSaveable { mutableStateOf(false) }
    val dirty = text != initial
    val focus = rememberModalFocus()
    fun save() { onSave(text); onClose() }
    fun cancel() { if (dirty) discarding = true else onClose() }
    TaskeniSheet(
        onDismissRequest = onClose,
        title = "Description",
        confirmDismiss = { if (text != initial) { discarding = true; false } else true },
        actions = {
            ModalButton("Cancel", onClick = ::cancel)
            ModalButton("Save", onClick = ::save, enabled = dirty)
        },
    ) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
                value = text,
                onValueChange = { text = it },
                placeholder = { Text("What does done look like?") },
                minLines = 6,
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 160.dp)
                    .focusRequester(focus)
                    .onPreviewKeyEvent { e ->
                        if (e.type == KeyEventType.KeyDown && e.key == Key.Enter && (e.isCtrlPressed || e.isMetaPressed)) { if (dirty) save() else onClose(); true } else false
                    },
            )
            Text(
                "Markdown works: **bold**, *italic*, `code`, lines starting with - for a list and - [ ] for a box.",
                style = MaterialTheme.typography.bodySmall, color = colors.secondary,
                modifier = Modifier.padding(horizontal = 4.dp),
            )
        }
    }
    if (discarding) {
        TaskeniConfirmDialog(
            title = "Discard your changes to the description?",
            confirm = "Discard changes",
            destructive = true,
            dismiss = "Keep editing",
            onConfirm = onClose,
            onDismiss = { discarding = false },
        )
    }
}

/** One duration field (iOS `DurationSheet`). [onConfirm] returns false to keep the dialog open. */
@Composable
private fun DurationDialog(title: String, initial: String, confirm: String, help: String, onClose: () -> Unit, onConfirm: (String) -> Boolean) {
    var text by rememberSaveable { mutableStateOf(initial) }
    val focus = rememberModalFocus()
    fun done() { if (onConfirm(text)) onClose() }
    TaskeniDialog(
        onDismissRequest = onClose,
        title = title,
        confirmButton = { ModalButton(confirm, onClick = ::done) },
        dismissButton = { ModalButton("Cancel", onClick = onClose) },
    ) {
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
    }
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
