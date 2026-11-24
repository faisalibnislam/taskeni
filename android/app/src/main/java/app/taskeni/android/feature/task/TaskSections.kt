package app.taskeni.android.feature.task

import android.text.format.DateUtils
import android.text.format.Formatter
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconToggleButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.LinearWavyProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.Avatar
import app.taskeni.android.designsystem.AvatarStack
import app.taskeni.android.designsystem.BoardTile
import app.taskeni.android.designsystem.CompletionCheck
import app.taskeni.android.designsystem.LabelChip
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.TaskeniCard
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.priority
import app.taskeni.android.feature.board.TipIconButton
import app.taskeni.android.feature.board.handCursor
import app.taskeni.android.domain.DueStatus
import app.taskeni.android.domain.DueText
import app.taskeni.android.model.Checklist
import app.taskeni.android.model.ChecklistItem
import app.taskeni.android.model.TaskComment
import app.taskeni.android.model.TaskDetail
import app.taskeni.android.model.TaskFile
import app.taskeni.android.model.TaskRef
import app.taskeni.android.model.TimeLog
import kotlinx.coroutines.delay

// ---------------------------------------------------------------------------------------------
// Header

@Composable
internal fun TaskHeader(
    state: TaskUiState,
    d: TaskDetail,
    actions: TaskActions,
    onOpenBoard: (String, String?) -> Unit,
    onOpenTask: (String) -> Unit,
) {
    val colors = TaskeniTheme.colors
    Column(Modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // Board › List
        Row(
            Modifier
                .clip(RoundedCornerShape(12.dp))
                .handCursor()
                .clickable(onClickLabel = "Open the board") { onOpenBoard(d.boardId, d.board) }
                .heightIn(min = 40.dp)
                .padding(horizontal = 4.dp, vertical = 4.dp)
                .semantics(mergeDescendants = true) { contentDescription = "${d.board}, ${d.list}" },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            BoardTile(state.boardIcon, state.boardColorHex, d.boardId, size = 22.dp)
            Spacer(Modifier.width(8.dp))
            Text(d.board, style = MaterialTheme.typography.labelLarge, color = colors.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false))
            if (d.list.isNotEmpty()) {
                LucideIcon("chevron-right", null, tint = colors.tertiary, size = 16.dp, modifier = Modifier.padding(horizontal = 2.dp))
                Text(d.list, style = MaterialTheme.typography.labelLarge, color = colors.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false))
            }
        }
        d.parent?.let { p ->
            Row(
                Modifier
                    .clip(RoundedCornerShape(12.dp))
                    .handCursor()
                    .clickable(onClickLabel = "Open the parent task") { onOpenTask(p.id) }
                    .padding(horizontal = 4.dp, vertical = 6.dp)
                    .semantics(mergeDescendants = true) {},
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LucideIcon("git-branch", null, tint = colors.tertiary, size = 16.dp)
                Spacer(Modifier.width(6.dp))
                Text("Part of ", style = MaterialTheme.typography.labelLarge, color = colors.tertiary)
                Text(p.title, style = MaterialTheme.typography.labelLarge, color = colors.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Row(verticalAlignment = Alignment.Top) {
            CompletionCheck(
                done = d.done,
                onToggle = actions::setDone,
                priority = d.priority,
                taskTitle = d.title,
                enabled = d.canEdit,
                modifier = Modifier.padding(top = 0.dp),
            )
            TitleField(d.title, d.canEdit, d.done, onSave = actions::setTitle, modifier = Modifier.weight(1f).padding(top = 7.dp, end = 4.dp))
        }
        val created = remember(d.createdBy, d.createdAt) {
            val by = d.createdBy ?: return@remember null
            val at = d.createdAt?.let { DateUtils.formatDateTime(null, it.toLong(), DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH) }
            if (at != null) "$by created this on $at" else "Created by $by"
        }
        if (created != null) Text(created, style = MaterialTheme.typography.bodySmall, color = colors.tertiary, modifier = Modifier.padding(start = 12.dp))
        if (state.otherTracker != null) {
            Note("clock", "${state.otherTracker} is tracking time", colors.info, colors.infoFill)
        }
        if (state.stale) {
            Note("cloud-off", "Couldn't refresh. Showing the copy saved on this device.", colors.warning, colors.warningFill)
        }
        if (!d.canEdit) {
            Note("lock", "You can see this task but not change it.", colors.secondary, colors.raised)
        }
    }
}

@Composable
private fun Note(icon: String, text: String, ink: androidx.compose.ui.graphics.Color, fill: androidx.compose.ui.graphics.Color) {
    Row(
        Modifier.padding(start = 8.dp).clip(RoundedCornerShape(10.dp)).background(fill).padding(horizontal = 10.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LucideIcon(icon, null, tint = ink, size = 16.dp)
        Spacer(Modifier.width(6.dp))
        Text(text, style = MaterialTheme.typography.labelLarge, color = ink)
    }
}

/** The title, edited in place: Enter or leaving the field saves it; an empty title is put back. */
@Composable
private fun TitleField(title: String, canEdit: Boolean, done: Boolean, onSave: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    var text by rememberSaveable(title) { mutableStateOf(title) }
    var focused by remember { mutableStateOf(false) }
    val focus = LocalFocusManager.current
    fun commit() {
        val t = text.replace('\n', ' ').trim()
        if (t.isEmpty()) text = title else if (t != title) onSave(t)
    }
    val style = TaskeniTheme.type.taskTitle.copy(
        color = if (done) colors.secondary else colors.ink,
        textDecoration = if (done && !focused) TextDecoration.LineThrough else null,
    )
    if (!canEdit) {
        Text(title, style = style, modifier = modifier.semantics { heading() })
        return
    }
    BasicTextField(
        value = text,
        onValueChange = { text = it.replace("\n", "") },
        textStyle = style,
        cursorBrush = SolidColor(colors.highlight),
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { commit(); focus.clearFocus() }),
        modifier = modifier
            .onFocusChanged { f ->
                if (focused && !f.isFocused) commit()
                focused = f.isFocused
            }
            .onPreviewKeyEvent { e ->
                if (e.type == KeyEventType.KeyDown && (e.key == Key.Enter || e.key == Key.NumPadEnter)) { commit(); focus.clearFocus(); true }
                else if (e.type == KeyEventType.KeyDown && e.key == Key.Escape) { text = title; focus.clearFocus(); true } else false
            }
            .semantics { contentDescription = "Title"; heading() },
    )
}

// ---------------------------------------------------------------------------------------------
// Properties

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun PropertiesCard(state: TaskUiState, d: TaskDetail, actions: TaskActions, onSheet: (TaskSheet) -> Unit, showTime: Boolean = true) {
    val colors = TaskeniTheme.colors
    val edit = d.canEdit
    TaskeniCard(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(vertical = 6.dp)) {
            PropertyRow("columns-3", "List", enabled = edit && state.lists.isNotEmpty(), value = d.list.ifEmpty { null }, placeholder = "No list",
                onClick = { onSheet(TaskSheet.Move) })
            PropertyRow(
                "users", "Assignees", enabled = edit, onClick = { onSheet(TaskSheet.People) },
                value = when (d.people.size) { 0 -> null; 1 -> d.people[0].name; else -> "${d.people.size} people" },
                placeholder = "Assign",
                spoken = d.people.joinToString { it.name },
                leading = if (d.people.isNotEmpty()) ({ AvatarStack(d.people, size = 24.dp, max = 4) }) else null,
            )
            val due = remember(d.dueDate, d.dueTime, d.done, state.today) { DueStatus.of(d.dueDate, d.dueTime, d.done, state.today) }
            PropertyRow(
                "calendar", "Due date", enabled = edit, onClick = { onSheet(TaskSheet.Due) },
                value = due.text.ifEmpty { null }, placeholder = "Add a date", spoken = due.spoken,
                valueColor = when (due.kind) {
                    DueStatus.Kind.OVERDUE -> colors.danger
                    DueStatus.Kind.TODAY -> colors.warning
                    else -> colors.ink
                },
                onClear = if (d.dueDate != null) ({ actions.setDue(null, null) }) else null,
                trailing = if (edit && d.dueDate != null) ({
                    TextButton(onClick = { onSheet(TaskSheet.DueTime) }) {
                        Text(if (d.dueTime == null) "Add time" else "Change time", style = MaterialTheme.typography.labelLarge)
                    }
                }) else null,
            )
            PropertyRow("calendar-days", "Start date", enabled = edit, onClick = { onSheet(TaskSheet.Start) },
                value = d.startDate?.let { DueText.label(it, state.today) }, placeholder = "Add a date",
                onClear = if (d.startDate != null) ({ actions.setStart(null) }) else null)
            PriorityRow(d.priority, edit, actions)
            PropertyRow(
                "tag", "Labels", enabled = edit, onClick = { onSheet(TaskSheet.Labels) },
                value = if (d.labelTags.isEmpty()) null else "", placeholder = "Add labels",
                spoken = d.labelTags.joinToString { it.name },
                leading = if (d.labelTags.isNotEmpty()) ({
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        d.labelTags.forEach { LabelChip(it) }
                    }
                }) else null,
            )
            PropertyRow(
                "alarm-clock", "Reminder", enabled = true, onClick = { onSheet(TaskSheet.Remind) },
                value = state.reminder?.let { r -> ReminderText.at(r.at.toLong()).replaceFirstChar { it.uppercase() } },
                placeholder = "Remind me",
                onClear = if (state.reminder != null) ({ actions.cancelReminder() }) else null,
                clearLabel = "Cancel reminder",
            )
            if (showTime && ((d.estimateMinutes ?: 0) > 0 || d.trackedMinutes > 0)) {
                PropertyRow("clock", "Time", enabled = false, onClick = {}, value = TimeText.summary(d.trackedMinutes, d.estimateMinutes), placeholder = "",
                    valueColor = if ((d.estimateMinutes ?: Int.MAX_VALUE) < d.trackedMinutes) colors.danger else colors.ink)
            }
        }
    }
}

@Composable
private fun PriorityRow(priority: String, edit: Boolean, actions: TaskActions) {
    val colors = TaskeniTheme.colors
    var open by rememberSaveable { mutableStateOf(false) }
    val look = colors.priority(priority)
    Box {
        PropertyRow(
            "flag", "Priority", enabled = edit, onClick = { open = true },
            value = if (priority == "none") null else look.label, placeholder = "No priority",
            leading = if (priority != "none") ({ Box(Modifier.size(10.dp).clip(CircleShape).background(look.dot)) }) else null,
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            for (p in listOf("urgent", "high", "medium", "low", "none")) {
                val l = colors.priority(p)
                DropdownMenuItem(
                    text = { Text(if (p == "none") "No priority" else l.label) },
                    leadingIcon = { LucideIcon("flag", null, tint = if (p == "none") colors.tertiary else l.dot, size = 20.dp) },
                    trailingIcon = if (p == priority) ({ LucideIcon("check", "Selected", size = 20.dp) }) else null,
                    onClick = { open = false; actions.setPriority(p) },
                )
            }
        }
    }
}

/**
 * One property: icon, label, value (or a placeholder). The whole row is one button for TalkBack
 * ("Due date, Today, 3:00 PM"), with Clear as a custom action. At large font sizes the label sits
 * above the value.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PropertyRow(
    icon: String,
    label: String,
    enabled: Boolean,
    onClick: () -> Unit,
    value: String?,
    placeholder: String,
    spoken: String? = null,
    valueColor: androidx.compose.ui.graphics.Color = TaskeniTheme.colors.ink,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    onClear: (() -> Unit)? = null,
    clearLabel: String = "Clear ${label.lowercase()}",
) {
    val colors = TaskeniTheme.colors
    val stacked = LocalDensity.current.fontScale >= 1.4f
    val shown = value != null
    val description = "$label, " + (spoken?.takeIf { it.isNotEmpty() } ?: value?.takeIf { it.isNotEmpty() } ?: placeholder)
    val valueContent: @Composable () -> Unit = {
        FlowRow(verticalArrangement = Arrangement.Center, horizontalArrangement = Arrangement.spacedBy(8.dp), itemVerticalAlignment = Alignment.CenterVertically) {
            leading?.invoke()
            if (!shown || value.isNotEmpty()) {
                Text(
                    if (shown) value else placeholder,
                    style = MaterialTheme.typography.bodyLarge,
                    color = if (shown) valueColor else colors.tertiary,
                    fontWeight = if (shown) FontWeight.Medium else FontWeight.Normal,
                )
            }
        }
    }
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .handCursor(enabled)
            .clickable(enabled = enabled, role = Role.Button, onClickLabel = "Change", onClick = onClick)
            .padding(start = 16.dp, end = if (trailing != null) 4.dp else 16.dp, top = 6.dp, bottom = 6.dp)
            .semantics(mergeDescendants = true) {
                contentDescription = description
                if (onClear != null && enabled) customActions = listOf(CustomAccessibilityAction(clearLabel) { onClear(); true })
            },
        verticalAlignment = if (stacked) Alignment.Top else Alignment.CenterVertically,
    ) {
        LucideIcon(icon, null, tint = colors.secondary, size = 20.dp, modifier = if (stacked) Modifier.padding(top = 4.dp) else Modifier)
        Spacer(Modifier.width(12.dp))
        if (stacked) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(label, style = MaterialTheme.typography.labelLarge, color = colors.secondary)
                valueContent()
            }
        } else {
            Text(label, style = MaterialTheme.typography.bodyMedium, color = colors.secondary, modifier = Modifier.width(104.dp))
            Box(Modifier.weight(1f)) { valueContent() }
        }
        trailing?.invoke()
    }
}

// ---------------------------------------------------------------------------------------------
// Description

@Composable
internal fun DescriptionCard(d: TaskDetail, onEdit: () -> Unit) {
    if (d.description.isBlank() && !d.canEdit) return
    val colors = TaskeniTheme.colors
    TaskeniCard(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp)) {
            CardTitle("Description", trailing = if (d.canEdit && d.description.isNotBlank()) ({
                TextButton(onClick = onEdit) { Text("Edit") }
            }) else null)
            if (d.description.isBlank()) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .border(1.dp, colors.separator, RoundedCornerShape(16.dp))
                        .clickable(role = Role.Button, onClickLabel = "Add a description", onClick = onEdit)
                        .padding(16.dp),
                ) {
                    Text("Add a description. What does done look like? Markdown works.", style = MaterialTheme.typography.bodyMedium, color = colors.tertiary)
                }
            } else {
                Box(Modifier.fillMaxWidth().clickable(enabled = d.canEdit, onClickLabel = "Edit the description", onClick = onEdit)) {
                    MarkdownText(d.description)
                }
            }
        }
    }
}

@Composable
private fun CardTitle(title: String, count: String? = null, icon: String? = null, trailing: (@Composable () -> Unit)? = null) {
    val colors = TaskeniTheme.colors
    Row(Modifier.fillMaxWidth().heightIn(min = 40.dp).padding(bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (icon != null) {
            LucideIcon(icon, null, tint = colors.secondary, size = 18.dp)
            Spacer(Modifier.width(8.dp))
        }
        Text(title, style = MaterialTheme.typography.titleMedium, color = colors.ink, modifier = Modifier.semantics { heading() })
        if (count != null) {
            Spacer(Modifier.width(8.dp))
            Text(count, style = MaterialTheme.typography.labelLarge, color = colors.secondary)
        }
        Spacer(Modifier.weight(1f))
        trailing?.invoke()
    }
}

// ---------------------------------------------------------------------------------------------
// Checklists

internal fun LazyListScope.checklistItems(state: TaskUiState, d: TaskDetail, actions: TaskActions, gutter: Dp) {
    val lists = d.checklists.ifEmpty { if (d.canEdit) listOf(Checklist("", "Checklist")) else emptyList() }
    items(lists, key = { "cl-${it.id}" }, contentType = { "checklist" }) { c ->
        Section(gutter) { ChecklistCard(c, d.canEdit, actions) }
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun ChecklistCard(c: Checklist, canEdit: Boolean, actions: TaskActions) {
    val colors = TaskeniTheme.colors
    val done = c.items.count { it.done }
    TaskeniCard(Modifier.fillMaxWidth().animateContentSize()) {
        Column(Modifier.padding(vertical = 12.dp)) {
            Box(Modifier.padding(horizontal = 16.dp)) {
                CardTitle(c.title.ifEmpty { "Checklist" }, count = if (c.items.isEmpty()) null else "$done/${c.items.size}", icon = "list-checks")
            }
            if (c.items.isNotEmpty()) {
                val progress = done.toFloat() / c.items.size
                LinearWavyProgressIndicator(
                    progress = { progress },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)
                        .semantics { contentDescription = "$done of ${c.items.size} done" },
                    color = colors.success,
                    trackColor = colors.track,
                )
            }
            c.items.forEach { item ->
                key(item.id) { ChecklistRow(item, canEdit, actions) }
            }
            if (canEdit) AddItemField(onAdd = { actions.addItem(it, c.id.ifEmpty { null }) })
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
private fun ChecklistRow(item: ChecklistItem, canEdit: Boolean, actions: TaskActions) {
    val colors = TaskeniTheme.colors
    var editing by rememberSaveable(item.id) { mutableStateOf(false) }
    var menu by rememberSaveable(item.id) { mutableStateOf(false) }
    val dismiss = rememberSwipeToDismissBoxState()
    LaunchedEffect(dismiss.currentValue) {
        if (dismiss.currentValue == SwipeToDismissBoxValue.EndToStart) actions.deleteItem(item)
    }
    SwipeToDismissBox(
        state = dismiss,
        enableDismissFromStartToEnd = false,
        enableDismissFromEndToStart = canEdit && !editing,
        backgroundContent = {
            Box(Modifier.fillMaxWidth().fillMaxHeight().background(colors.swipeDestructive).padding(horizontal = 20.dp), contentAlignment = Alignment.CenterEnd) {
                LucideIcon("trash", null, tint = androidx.compose.ui.graphics.Color.White, size = 20.dp)
            }
        },
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .background(colors.surface)
                .heightIn(min = 48.dp)
                .padding(start = 4.dp, end = 8.dp)
                .semantics {
                    if (canEdit) customActions = listOf(
                        CustomAccessibilityAction("Rename") { editing = true; true },
                        CustomAccessibilityAction("Delete") { actions.deleteItem(item); true },
                    )
                },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Checkbox(
                checked = item.done,
                onCheckedChange = { actions.toggleItem(item) },
                enabled = canEdit,
                colors = CheckboxDefaults.colors(checkedColor = colors.success, uncheckedColor = colors.tertiary),
                modifier = Modifier.semantics { contentDescription = item.text },
            )
            if (editing) {
                InlineEdit(item.text, onDone = { t -> editing = false; actions.renameItem(item, t) }, onCancel = { editing = false }, modifier = Modifier.weight(1f))
            } else {
                Box(Modifier.weight(1f)) {
                    Text(
                        item.text,
                        style = MaterialTheme.typography.bodyLarge.copy(
                            color = if (item.done) colors.secondary else colors.ink,
                            textDecoration = if (item.done) TextDecoration.LineThrough else null,
                        ),
                        modifier = Modifier
                            .fillMaxWidth()
                            .combinedClickable(
                                enabled = canEdit,
                                onClickLabel = "Rename",
                                onLongClickLabel = "More actions",
                                onLongClick = { menu = true },
                                onClick = { editing = true },
                            )
                            .padding(vertical = 10.dp),
                    )
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        DropdownMenuItem(text = { Text("Rename") }, leadingIcon = { LucideIcon("pencil", null, size = 20.dp) }, onClick = { menu = false; editing = true })
                        DropdownMenuItem(text = { Text("Delete", color = colors.danger) }, leadingIcon = { LucideIcon("trash", null, tint = colors.danger, size = 20.dp) },
                            onClick = { menu = false; actions.deleteItem(item) })
                    }
                }
            }
        }
    }
}

@Composable
private fun InlineEdit(initial: String, onDone: (String) -> Unit, onCancel: () -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    var text by rememberSaveable { mutableStateOf(initial) }
    val focus = remember { FocusRequester() }
    var wasFocused by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { focus.requestFocus() }
    BasicTextField(
        value = text,
        onValueChange = { text = it.replace("\n", "") },
        textStyle = MaterialTheme.typography.bodyLarge.copy(color = colors.ink),
        cursorBrush = SolidColor(colors.highlight),
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { onDone(text) }),
        modifier = modifier
            .focusRequester(focus)
            .onFocusChanged { f -> if (wasFocused && !f.isFocused) onDone(text); wasFocused = f.isFocused }
            .onPreviewKeyEvent { e ->
                when {
                    e.type != KeyEventType.KeyDown -> false
                    e.key == Key.Enter || e.key == Key.NumPadEnter -> { onDone(text); true }
                    e.key == Key.Escape -> { onCancel(); true }
                    else -> false
                }
            }
            .clip(RoundedCornerShape(8.dp))
            .background(colors.sunken)
            .padding(horizontal = 8.dp, vertical = 10.dp)
            .semantics { contentDescription = "Item" },
    )
}

/** "Add an item": Enter adds it and keeps the field open for the next one. */
@Composable
private fun AddItemField(onAdd: (String) -> Unit) {
    val colors = TaskeniTheme.colors
    var text by rememberSaveable { mutableStateOf("") }
    fun add() {
        if (text.isNotBlank()) { onAdd(text); text = "" }
    }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(start = 16.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        LucideIcon("plus", null, tint = colors.tertiary, size = 20.dp)
        Spacer(Modifier.width(14.dp))
        Box(Modifier.weight(1f).padding(vertical = 10.dp)) {
            if (text.isEmpty()) Text("Add an item", style = MaterialTheme.typography.bodyLarge, color = colors.tertiary)
            BasicTextField(
                value = text,
                onValueChange = { text = it.replace("\n", "") },
                textStyle = MaterialTheme.typography.bodyLarge.copy(color = colors.ink),
                cursorBrush = SolidColor(colors.highlight),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { add() }),
                modifier = Modifier.fillMaxWidth()
                    .onPreviewKeyEvent { e -> if (e.type == KeyEventType.KeyDown && (e.key == Key.Enter || e.key == Key.NumPadEnter)) { add(); true } else false }
                    .semantics { contentDescription = "Add an item" },
            )
        }
        if (text.isNotBlank()) TextButton(onClick = { add() }) { Text("Add") }
    }
}

// ---------------------------------------------------------------------------------------------
// Time

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TimeCard(state: TaskUiState, d: TaskDetail, actions: TaskActions, onSheet: (TaskSheet) -> Unit) {
    val est = d.estimateMinutes?.takeIf { it > 0 }
    if (!d.canEdit && d.trackedMinutes <= 0 && est == null) return
    val colors = TaskeniTheme.colors
    val over = est != null && d.trackedMinutes > est
    // The entry being deleted, by id, so the confirmation survives rotation and resizing.
    var confirmId by rememberSaveable { mutableStateOf<String?>(null) }
    val confirm = confirmId?.let { id -> state.entries.firstOrNull { it.log.id == id }?.log }
    TaskeniCard(Modifier.fillMaxWidth().animateContentSize()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            CardTitle("Time", icon = "clock")
            Text(
                TimeText.summary(d.trackedMinutes, est),
                style = TaskeniTheme.type.taskNameEmphasized,
                color = if (over) colors.danger else colors.ink,
            )
            if (est != null) {
                LinearProgressIndicator(
                    progress = { (d.trackedMinutes.toFloat() / est).coerceIn(0f, 1f) },
                    modifier = Modifier.fillMaxWidth().semantics { contentDescription = "${TimeText.format(d.trackedMinutes)} of ${TimeText.format(est)}" },
                    color = if (over) colors.danger else colors.accent,
                    trackColor = colors.track,
                    drawStopIndicator = {},
                )
            }
            if (d.canEdit) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val running = state.myTimerStartedAt
                    if (running != null) {
                        Button(
                            onClick = actions::toggleTimer,
                            enabled = !state.timerBusy,
                            colors = ButtonDefaults.buttonColors(containerColor = colors.danger, contentColor = colors.page),
                            modifier = Modifier.semantics { contentDescription = "Stop timer and log the time" },
                        ) {
                            LucideIcon("square-stop", null, size = 18.dp)
                            Spacer(Modifier.width(8.dp))
                            Text("Stop · ")
                            TimerClock(running)
                        }
                    } else {
                        Button(onClick = actions::toggleTimer, enabled = !state.timerBusy) {
                            LucideIcon("play", null, size = 18.dp)
                            Spacer(Modifier.width(8.dp))
                            Text("Start timer")
                        }
                    }
                    FilledTonalButton(onClick = { onSheet(TaskSheet.Log) }) {
                        LucideIcon("plus", null, size = 18.dp)
                        Spacer(Modifier.width(6.dp))
                        Text("Log time")
                    }
                    OutlinedButton(onClick = { onSheet(TaskSheet.Estimate) }) {
                        Text(if (est == null) "Estimate" else "Estimate ${TimeText.format(est)}")
                    }
                }
            }
            if (state.entries.isNotEmpty()) {
                HorizontalDivider(color = colors.separator)
                state.entries.take(6).forEach { e -> key(e.log.id) { TimeEntry(e, d.canEdit, onRemove = { confirmId = e.log.id }) } }
                if (state.entries.size > 6) {
                    val n = state.entries.size - 6
                    Text(if (n == 1) "1 earlier entry" else "$n earlier entries", style = MaterialTheme.typography.bodySmall, color = colors.tertiary)
                }
            }
        }
    }
    confirm?.let { log ->
        AlertDialog(
            onDismissRequest = { confirmId = null },
            title = { Text("Delete this time entry?") },
            text = { Text("This can't be undone.") },
            confirmButton = { TextButton(onClick = { confirmId = null; actions.removeEntry(log) }) { Text("Delete entry", color = colors.danger) } },
            dismissButton = { TextButton(onClick = { confirmId = null }) { Text("Cancel") } },
        )
    }
}

/** A running timer's clock, ticking once a second (only this text recomposes). */
@Composable
private fun TimerClock(startedAt: Double) {
    val now by produceState(System.currentTimeMillis(), startedAt) {
        while (true) { delay(1_000); value = System.currentTimeMillis() }
    }
    Text(TimeText.clock(startedAt, now), style = MaterialTheme.typography.labelLarge.copy(fontFeatureSettings = "tnum"))
}

@Composable
private fun TimeEntry(e: TimeEntryRow, canEdit: Boolean, onRemove: () -> Unit) {
    val colors = TaskeniTheme.colors
    val ago = remember(e.log.at) { relative(e.log.at) }
    Row(Modifier.fillMaxWidth().heightIn(min = 40.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Text(e.text, style = MaterialTheme.typography.bodyLarge.copy(fontFeatureSettings = "tnum"), color = colors.ink, fontWeight = FontWeight.Medium,
            modifier = Modifier.width(72.dp))
        Text("${e.log.userName.ifEmpty { "Someone" }} · $ago", style = MaterialTheme.typography.bodyMedium, color = colors.secondary, modifier = Modifier.weight(1f))
        if (canEdit && e.log.mine) {
            TipIconButton("Remove entry", onClick = onRemove) { LucideIcon("x", "Remove ${e.text} entry", tint = colors.tertiary, size = 18.dp) }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Related tasks and files

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun RefsCard(title: String, icon: String, refs: List<TaskRef>, onOpen: (String) -> Unit, showKeys: Boolean, showProgress: Boolean = false) {
    val colors = TaskeniTheme.colors
    val done = refs.count { it.done }
    TaskeniCard(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(vertical = 12.dp)) {
            Box(Modifier.padding(horizontal = 16.dp)) {
                CardTitle(title, icon = icon, count = when {
                    showProgress -> "$done of ${refs.size} done"
                    refs.size > 1 -> "${refs.size}"
                    else -> null
                })
            }
            if (showProgress) {
                LinearWavyProgressIndicator(
                    progress = { done.toFloat() / refs.size.coerceAtLeast(1) },
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                    color = colors.success,
                    trackColor = colors.track,
                )
            }
            refs.forEach { r ->
                key(r.id) {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = 52.dp)
                            .handCursor()
                            .handCursor()
                            .clickable(onClickLabel = "Open") { onOpen(r.id.ifEmpty { r.key }) }
                            .padding(horizontal = 16.dp, vertical = 8.dp)
                            .semantics(mergeDescendants = true) { stateDescription = if (r.done) "Done" else "Not done" },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        LucideIcon(if (r.done) "circle-check" else "circle", null, tint = if (r.done) colors.success else colors.tertiary, size = 20.dp)
                        Spacer(Modifier.width(12.dp))
                        Text(r.title, style = TaskeniTheme.type.taskName.copy(
                            color = if (r.done) colors.secondary else colors.ink,
                            textDecoration = if (r.done) TextDecoration.LineThrough else null,
                        ), modifier = Modifier.weight(1f))
                        if (showKeys && r.key.isNotEmpty()) {
                            Spacer(Modifier.width(8.dp))
                            Text(r.key, style = TaskeniTheme.type.key, color = colors.tertiary)
                        }
                        LucideIcon("chevron-right", null, tint = colors.tertiary, size = 18.dp, modifier = Modifier.padding(start = 4.dp))
                    }
                }
            }
        }
    }
}

@Composable
internal fun FilesCard(files: List<TaskFile>) {
    val colors = TaskeniTheme.colors
    val context = LocalContext.current
    TaskeniCard(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(vertical = 12.dp)) {
            Box(Modifier.padding(horizontal = 16.dp)) { CardTitle("Files", icon = "paperclip", count = if (files.size > 1) "${files.size}" else null) }
            files.forEach { f ->
                key(f.id) {
                    val size = remember(f.size) { f.size?.let { Formatter.formatShortFileSize(context, it) } }
                    val (icon, fill) = fileLook(f.mime)
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = 56.dp)
                            .handCursor()
                            .clickable(onClickLabel = "Open") {
                                val url = f.url
                                if (url == null || !openUrl(context, url)) {
                                    android.widget.Toast.makeText(context, "Couldn't open ${f.name}. Check your connection and try again.", android.widget.Toast.LENGTH_SHORT).show()
                                }
                            }
                            .padding(horizontal = 16.dp, vertical = 8.dp)
                            .semantics(mergeDescendants = true) {},
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(fill(colors)), contentAlignment = Alignment.Center) {
                            LucideIcon(icon, null, tint = colors.ink, size = 18.dp)
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(f.name, style = MaterialTheme.typography.bodyLarge, color = colors.ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            if (size != null) Text(size, style = MaterialTheme.typography.bodySmall, color = colors.secondary)
                        }
                        LucideIcon("arrow-up-right", null, tint = colors.tertiary, size = 18.dp)
                    }
                }
            }
        }
    }
}

/** An icon by kind, as iOS: images eye, video monitor, documents file-text. */
internal fun fileLook(mime: String?): Pair<String, (app.taskeni.android.designsystem.TaskeniColors) -> androidx.compose.ui.graphics.Color> = when {
    mime == null -> "paperclip" to { c -> c.raised }
    mime.startsWith("image/") -> "eye" to { c -> c.infoFill }
    mime.startsWith("video/") -> "monitor" to { c -> c.warningFill }
    mime == "application/pdf" || mime.startsWith("text/") -> "file-text" to { c -> c.dangerFill }
    else -> "file-text" to { c -> c.raised }
}

// ---------------------------------------------------------------------------------------------
// Comments and history

internal fun LazyListScope.commentItems(state: TaskUiState, d: TaskDetail, actions: TaskActions, gutter: Dp) {
    item("comments-title", contentType = "title") {
        Section(gutter) {
            Box(Modifier.padding(horizontal = 4.dp, vertical = 4.dp)) {
                CardTitle("Comments", count = if (d.comments.isEmpty()) null else "${d.comments.size}", icon = "message-square")
            }
        }
    }
    if (d.comments.isEmpty()) {
        item("comments-empty", contentType = "empty") {
            Section(gutter) {
                Text("No comments yet. Mention someone with @their name.", style = MaterialTheme.typography.bodyMedium,
                    color = TaskeniTheme.colors.secondary, modifier = Modifier.padding(horizontal = 8.dp))
            }
        }
    }
    items(d.comments, key = { "c-${it.id}" }, contentType = { "comment" }) { c ->
        Section(gutter) { CommentRow(c, pending = c.id.startsWith("tmp_"), onLike = { actions.like(c) }) }
    }
}

@Composable
private fun CommentRow(c: TaskComment, pending: Boolean, onLike: () -> Unit) {
    val colors = TaskeniTheme.colors
    val ago = remember(c.at) { relative(c.at) }
    val name = if (c.mine) "You" else c.author.name.ifEmpty { "Someone" }
    TaskeniCard(Modifier.fillMaxWidth()) {
        Row(Modifier.padding(start = 14.dp, top = 12.dp, end = 4.dp, bottom = 4.dp)) {
            Avatar(c.author, size = 32.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Row(Modifier.semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                    Text(name, style = MaterialTheme.typography.titleSmall, color = colors.ink)
                    Spacer(Modifier.width(6.dp))
                    Text(
                        if (pending) "Sending…" else ago + if (c.edited) " · edited" else "",
                        style = MaterialTheme.typography.bodySmall, color = colors.tertiary,
                    )
                }
                Spacer(Modifier.height(4.dp))
                MarkdownText(c.body)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconToggleButton(
                        checked = c.liked,
                        onCheckedChange = { onLike() },
                        enabled = !pending,
                        modifier = Modifier.offset(x = (-12).dp).semantics {
                            contentDescription = "Like"
                            stateDescription = (if (c.liked) "Liked" else "Not liked") + if (c.likes > 0) ", ${c.likes}" else ""
                        },
                    ) {
                        LucideIcon("thumbs-up", null, tint = if (c.liked) colors.highlight else colors.tertiary, size = 18.dp)
                    }
                    if (c.likes > 0) Text("${c.likes}", style = MaterialTheme.typography.labelLarge, color = if (c.liked) colors.highlight else colors.secondary,
                        modifier = Modifier.offset(x = (-12).dp))
                }
            }
        }
    }
}

internal fun LazyListScope.historyItems(d: TaskDetail, open: Boolean, onToggle: () -> Unit, gutter: Dp) {
    item("history-title", contentType = "title") {
        Section(gutter) {
            val colors = TaskeniTheme.colors
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .clickable(onClick = onToggle)
                    .heightIn(min = 48.dp)
                    .padding(horizontal = 4.dp)
                    .semantics(mergeDescendants = true) {
                        stateDescription = if (open) "Expanded" else "Collapsed"
                        onClick(if (open) "Collapse" else "Expand") { onToggle(); true }
                    },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LucideIcon("history", null, tint = colors.secondary, size = 18.dp)
                Spacer(Modifier.width(8.dp))
                Text("History", style = MaterialTheme.typography.titleMedium, color = colors.ink, modifier = Modifier.semantics { heading() })
                Spacer(Modifier.width(8.dp))
                Text("${d.activity.size}", style = MaterialTheme.typography.labelLarge, color = colors.secondary)
                Spacer(Modifier.weight(1f))
                LucideIcon(if (open) "chevron-up" else "chevron-down", null, tint = colors.secondary, size = 20.dp)
            }
        }
    }
    if (open) items(d.activity.sortedByDescending { it.at }, key = { "a-${it.id}" }, contentType = { "activity" }) { a ->
        Section(gutter) {
            val colors = TaskeniTheme.colors
            val ago = remember(a.at) { relative(a.at) }
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 2.dp).semantics(mergeDescendants = true) {}) {
                Box(Modifier.padding(top = 7.dp).size(6.dp).clip(CircleShape).background(colors.tertiary))
                Spacer(Modifier.width(12.dp))
                Text(
                    androidx.compose.ui.text.buildAnnotatedString {
                        pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Medium, color = colors.ink))
                        append(a.who.ifEmpty { "Someone" })
                        pop()
                        append(" ")
                        append(a.text)
                    },
                    style = MaterialTheme.typography.bodyMedium, color = colors.secondary, modifier = Modifier.weight(1f),
                )
                Spacer(Modifier.width(8.dp))
                Text(ago, style = MaterialTheme.typography.bodySmall, color = colors.tertiary)
            }
        }
    }
}

/** "5 min. ago", "Yesterday", "Nov 18". */
internal fun relative(atMs: Double): String {
    val at = atMs.toLong()
    val now = System.currentTimeMillis()
    return if (now - at < 60_000) "Just now"
    else DateUtils.getRelativeTimeSpanString(at, now, DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE).toString()
}
