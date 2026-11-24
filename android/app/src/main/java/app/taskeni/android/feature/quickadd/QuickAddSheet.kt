package app.taskeni.android.feature.quickadd

import androidx.compose.foundation.background
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.designsystem.BoardTile
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.ModalButton
import app.taskeni.android.designsystem.ModalTitle
import app.taskeni.android.designsystem.ModalTokens
import app.taskeni.android.designsystem.TaskeniSheet
import app.taskeni.android.designsystem.modalContainer
import app.taskeni.android.designsystem.modalsAsDialogs
import app.taskeni.android.designsystem.TaskeniColors
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.priority
import app.taskeni.android.feature.board.TipIconButton
import app.taskeni.android.domain.QuickAddPriority
import app.taskeni.android.domain.QuickAddToken
import app.taskeni.android.shell.LocalNavigator
import kotlinx.coroutines.delay

/**
 * Quick add: one line, understood as you type ("Write brief fri 3pm !high #Launch @Marco"). A
 * full-height bottom sheet on phones, a centred panel on wide windows.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QuickAddSheet(boardId: String?, listId: String?, text: String?, onDismiss: () -> Unit) {
    val vm: QuickAddViewModel = hiltViewModel()
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    val haptics = LocalHapticFeedback.current
    ApplyOnce(listOf(boardId, listId, text).joinToString("\u0000")) { vm.open(boardId, listId, text) }
    LaunchedEffect(vm) {
        vm.events.collect { e ->
            when (e) {
                QuickAddEvent.Close -> onDismiss()
                QuickAddEvent.Success -> haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                QuickAddEvent.Failure -> haptics.performHapticFeedback(HapticFeedbackType.Reject)
            }
        }
    }
    val actions = remember(vm, nav) {
        object : QuickAddActions by vm {
            override fun create(onOpen: (String) -> Unit) = vm.create { nav.openTask(it) }
        }
    }
    QuickAddModal(state, actions, onDismiss)
}

/**
 * The modal around [QuickAddContent] ([TaskeniSheet]): a full-height bottom sheet on phones (the
 * keyboard pushes the actions up), a centred dialog of bounded width on wide windows.
 */
@Composable
internal fun QuickAddModal(state: QuickAddUiState, actions: QuickAddActions, onDismiss: () -> Unit, autoFocus: Boolean = true) {
    val wide = modalsAsDialogs()
    TaskeniSheet(onDismissRequest = onDismiss, title = null, fillHeight = true) {
        QuickAddContent(
            state, actions, onClose = onDismiss,
            modifier = if (wide) Modifier.padding(top = 16.dp) else Modifier.fillMaxHeight(),
            autoFocus = autoFocus,
            pinActions = !wide,
        )
    }
}

/**
 * Runs [apply] once per [request]. When the activity is recreated (rotation, folding, resizing) the
 * view model still holds the draft, and applying the same request again would overwrite what was typed.
 */
@Composable
internal fun ApplyOnce(request: String, apply: () -> Unit) {
    var applied by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(request) {
        if (applied != request) {
            apply()
            applied = request
        }
    }
}

/** Quick add on a card, as the wide-window dialog shows it (screenshots and previews). */
@Composable
fun QuickAddPanel(state: QuickAddUiState, actions: QuickAddActions, onClose: () -> Unit, modifier: Modifier = Modifier, autoFocus: Boolean = true) {
    Surface(modifier, shape = ModalTokens.dialogShape, color = modalContainer, tonalElevation = 0.dp, shadowElevation = 6.dp) {
        QuickAddContent(state, actions, onClose, Modifier.padding(top = 16.dp), autoFocus = autoFocus)
    }
}

@OptIn(ExperimentalLayoutApi::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun QuickAddContent(
    state: QuickAddUiState,
    actions: QuickAddActions,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    autoFocus: Boolean = true,
    /** Keep Cancel and Create at the bottom of a full-height sheet (above the keyboard). */
    pinActions: Boolean = false,
) {
    val colors = TaskeniTheme.colors
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) {
        if (autoFocus) { delay(250); runCatching { focus.requestFocus() } }
    }
    Column(
        modifier.onPreviewKeyEvent { e ->
            if (e.type == KeyEventType.KeyDown && (e.key == Key.Enter || e.key == Key.NumPadEnter) && (e.isCtrlPressed || e.isMetaPressed)) {
                if (state.canCreate) actions.create()
                true
            } else if (e.type == KeyEventType.KeyDown && e.key == Key.Escape) { onClose(); true } else false
        },
    ) {
        // Title
        Row(Modifier.fillMaxWidth().padding(start = 24.dp, end = 12.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            ModalTitle("New task")
            if (!state.online) {
                Spacer(Modifier.width(10.dp))
                Row(
                    Modifier.clip(RoundedCornerShape(8.dp)).background(colors.warningFill).padding(horizontal = 8.dp, vertical = 3.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    LucideIcon("cloud-off", null, tint = colors.warning, size = 14.dp)
                    Spacer(Modifier.width(4.dp))
                    Text("Offline", style = MaterialTheme.typography.labelMedium, color = colors.warning)
                }
            }
            Spacer(Modifier.weight(1f))
            TipIconButton("Close (Esc)", onClick = onClose) { LucideIcon("x", "Close", tint = colors.secondary) }
        }
        Column(
            Modifier.weight(1f, fill = pinActions).verticalScroll(rememberScrollState()).padding(horizontal = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            LineField(state, actions, Modifier.focusRequester(focus))
            Tokens(state)
            QuickChips(state, actions)
            Destination(state, actions)
            if (state.showDescription) {
                OutlinedTextField(
                    value = state.description,
                    onValueChange = actions::onDescription,
                    label = { Text("Description") },
                    minLines = 2,
                    maxLines = 6,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
                )
            } else {
                TextButton(onClick = actions::showDescription, modifier = Modifier.padding(start = 0.dp)) {
                    LucideIcon("file-text", null, size = 18.dp)
                    Spacer(Modifier.width(8.dp))
                    Text("Add a description")
                }
            }
            state.error?.let {
                Row(Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Assertive }, verticalAlignment = Alignment.Top) {
                    LucideIcon("triangle-alert", null, tint = colors.danger, size = 18.dp, modifier = Modifier.padding(top = 1.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(it, style = MaterialTheme.typography.bodyMedium, color = colors.danger)
                }
            }
            state.added?.let {
                Row(Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }, verticalAlignment = Alignment.CenterVertically) {
                    LucideIcon("circle-check", null, tint = colors.success, size = 18.dp)
                    Spacer(Modifier.width(8.dp))
                    Text(it, style = MaterialTheme.typography.bodyMedium, color = colors.success)
                }
            }
            KeepAdding(state.keepAdding, actions::setKeepAdding)
            Spacer(Modifier.heightIn(min = 4.dp))
        }
        HorizontalDivider(color = colors.separator)
        FlowRow(
            Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(ModalTokens.buttonGap, Alignment.End),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            ModalButton("Cancel", onClick = onClose)
            Button(
                onClick = { actions.create() },
                enabled = state.canCreate,
                modifier = Modifier.semantics { contentDescription = if (state.sending) "Creating" else "Create task" },
            ) {
                if (state.sending) {
                    LoadingIndicator(Modifier.size(20.dp), color = MaterialTheme.colorScheme.onPrimary)
                    Spacer(Modifier.width(8.dp))
                    Text("Creating…")
                } else {
                    LucideIcon("plus", null, size = 18.dp)
                    Spacer(Modifier.width(6.dp))
                    Text("Create task")
                }
            }
        }
    }
}

/** The line, with what the parser understood tinted in place. */
@Composable
private fun LineField(state: QuickAddUiState, actions: QuickAddActions, modifier: Modifier) {
    val colors = TaskeniTheme.colors
    val tokens = state.parsed?.tokens.orEmpty()
    val highlight = remember(tokens, colors) { TokenHighlight(tokens, SpanStyle(background = colors.highlightFill, color = colors.ink, fontWeight = FontWeight.Medium)) }
    TextField(
        value = state.line,
        onValueChange = actions::onText,
        placeholder = { Text("Review launch email tomorrow 3pm", style = TaskeniTheme.type.taskName) },
        textStyle = TaskeniTheme.type.taskName.copy(color = colors.ink),
        minLines = 2,
        maxLines = 5,
        visualTransformation = highlight,
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
        shape = RoundedCornerShape(20.dp),
        colors = TextFieldDefaults.colors(
            focusedContainerColor = colors.sunken, unfocusedContainerColor = colors.sunken,
            focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent,
            cursorColor = colors.highlight,
        ),
        modifier = modifier.fillMaxWidth().semantics { contentDescription = "New task" },
    )
}

/** Tints the parsed tokens without changing the text (offsets map one to one). */
private class TokenHighlight(private val tokens: List<QuickAddToken>, private val style: SpanStyle) : VisualTransformation {
    override fun filter(text: AnnotatedString): TransformedText {
        if (tokens.isEmpty()) return TransformedText(text, OffsetMapping.Identity)
        val out = buildAnnotatedString {
            append(text)
            for (t in tokens) {
                val s = t.start.coerceIn(0, text.length)
                val e = t.end.coerceIn(s, text.length)
                if (e > s) addStyle(style, s, e)
            }
        }
        return TransformedText(out, OffsetMapping.Identity)
    }

    override fun equals(other: Any?) = other is TokenHighlight && other.tokens == tokens && other.style == style
    override fun hashCode() = tokens.hashCode() * 31 + style.hashCode()
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Tokens(state: QuickAddUiState) {
    val colors = TaskeniTheme.colors
    val tokens = state.parsed?.tokens.orEmpty()
    if (tokens.isEmpty()) {
        Text(
            "Add details as you type: @person  #label  !priority  “tomorrow 3pm”  “every monday”",
            style = MaterialTheme.typography.bodySmall,
            color = colors.secondary,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        return
    }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        tokens.forEach { t ->
            val (ink, fill) = tokenColors(t, colors)
            Row(
                Modifier
                    .clip(RoundedCornerShape(10.dp))
                    .background(fill)
                    .padding(horizontal = 10.dp, vertical = 6.dp)
                    .clearAndSetSemantics { contentDescription = spoken(t) },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LucideIcon(tokenIcon(t.kind), null, tint = ink, size = 16.dp)
                Spacer(Modifier.width(6.dp))
                Text(t.display, style = MaterialTheme.typography.labelLarge, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

internal fun tokenIcon(kind: QuickAddToken.Kind) = when (kind) {
    QuickAddToken.Kind.DATE -> "calendar"
    QuickAddToken.Kind.TIME -> "clock"
    QuickAddToken.Kind.PRIORITY -> "flag"
    QuickAddToken.Kind.LABEL -> "tag"
    QuickAddToken.Kind.ASSIGNEE -> "user"
    QuickAddToken.Kind.REPEAT -> "repeat"
}

/** What TalkBack says for a chip (iOS `QuickAddView.spoken`). */
internal fun spoken(t: QuickAddToken) = when (t.kind) {
    QuickAddToken.Kind.DATE -> "Due ${t.display}"
    QuickAddToken.Kind.TIME -> "At ${t.display}"
    QuickAddToken.Kind.PRIORITY -> "Priority ${t.display}"
    QuickAddToken.Kind.LABEL -> "Label ${t.display}"
    QuickAddToken.Kind.ASSIGNEE -> "Assign to ${t.display}"
    QuickAddToken.Kind.REPEAT -> "Repeats ${t.display}"
}

private fun tokenColors(t: QuickAddToken, c: TaskeniColors): Pair<Color, Color> = when (t.kind) {
    QuickAddToken.Kind.PRIORITY -> c.priority(t.value).ink to c.raised
    QuickAddToken.Kind.DATE, QuickAddToken.Kind.TIME -> c.info to c.infoFill
    QuickAddToken.Kind.LABEL -> c.success to c.successFill
    QuickAddToken.Kind.ASSIGNEE -> c.ink to c.highlightFill
    QuickAddToken.Kind.REPEAT -> c.warning to c.warningFill
}

/** Today, Tomorrow, Next week and Priority: they override what the line says. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun QuickChips(state: QuickAddUiState, actions: QuickAddActions) {
    val colors = TaskeniTheme.colors
    var priorityMenu by rememberSaveable { mutableStateOf(false) }
    val chipColors = FilterChipDefaults.filterChipColors(
        selectedContainerColor = colors.accent, selectedLabelColor = colors.onAccent, selectedLeadingIconColor = colors.onAccent,
    )
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        QuickDue.entries.forEach { d ->
            val on = state.due == d
            FilterChip(
                selected = on,
                onClick = { actions.pickDue(if (on) null else d) },
                label = { Text(d.label) },
                leadingIcon = if (on) ({ LucideIcon("check", null, size = 16.dp) }) else ({ LucideIcon("calendar", null, size = 16.dp) }),
                colors = chipColors,
                modifier = Modifier.semantics { contentDescription = "Due ${d.label.lowercase()}" },
            )
        }
        Box {
            val p = state.priority
            val look = colors.priority(p?.raw ?: "none")
            FilterChip(
                selected = p != null && p != QuickAddPriority.NONE,
                onClick = { priorityMenu = true },
                label = { Text(if (p == null || p == QuickAddPriority.NONE) "Priority" else p.label) },
                leadingIcon = { LucideIcon("flag", null, size = 16.dp, tint = if (p != null && p != QuickAddPriority.NONE) look.dot else colors.secondary) },
                trailingIcon = { LucideIcon("chevron-down", null, size = 16.dp) },
                colors = FilterChipDefaults.filterChipColors(selectedContainerColor = colors.raised, selectedLabelColor = colors.ink),
                modifier = Modifier.semantics { stateDescription = p?.label ?: "From the line" },
            )
            DropdownMenu(expanded = priorityMenu, onDismissRequest = { priorityMenu = false }) {
                for (option in listOf(QuickAddPriority.URGENT, QuickAddPriority.HIGH, QuickAddPriority.MEDIUM, QuickAddPriority.LOW, QuickAddPriority.NONE)) {
                    val l = colors.priority(option.raw)
                    DropdownMenuItem(
                        text = { Text(if (option == QuickAddPriority.NONE) "No priority" else option.label) },
                        leadingIcon = { LucideIcon("flag", null, tint = if (option == QuickAddPriority.NONE) colors.tertiary else l.dot, size = 20.dp) },
                        trailingIcon = if (state.priority == option) ({ LucideIcon("check", "Selected", size = 20.dp) }) else null,
                        onClick = { priorityMenu = false; actions.pickPriority(option) },
                    )
                }
                if (state.priority != null) {
                    HorizontalDivider()
                    DropdownMenuItem(text = { Text("Use the line's priority") }, onClick = { priorityMenu = false; actions.pickPriority(null) })
                }
            }
        }
    }
}

/** Board and list pickers. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Destination(state: QuickAddUiState, actions: QuickAddActions) {
    val colors = TaskeniTheme.colors
    var boardMenu by rememberSaveable { mutableStateOf(false) }
    var listMenu by rememberSaveable { mutableStateOf(false) }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box {
            Picker(
                label = "Board",
                value = state.board?.name ?: if (state.loadingBoards) "Loading boards…" else "Choose a board",
                leading = { state.board?.let { BoardTile(it.icon, it.colorHex, it.id, size = 22.dp) } ?: LucideIcon("columns-3", null, size = 20.dp, tint = colors.secondary) },
                onClick = { boardMenu = true },
                enabled = state.boards.isNotEmpty(),
            )
            DropdownMenu(expanded = boardMenu, onDismissRequest = { boardMenu = false }, modifier = Modifier.heightIn(max = 360.dp)) {
                state.boards.forEach { b ->
                    DropdownMenuItem(
                        text = { Text(b.name, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                        leadingIcon = { BoardTile(b.icon, b.colorHex, b.id, size = 24.dp) },
                        trailingIcon = if (b.id == state.boardId) ({ LucideIcon("check", "Selected", size = 20.dp) }) else if (b.starred) ({ LucideIcon("star", "Starred", size = 16.dp, tint = colors.tertiary) }) else null,
                        onClick = { boardMenu = false; actions.pickBoard(b.id) },
                    )
                }
            }
        }
        val lists = state.board?.lists.orEmpty()
        if (lists.isNotEmpty()) {
            Box {
                Picker(
                    label = "List",
                    value = state.list?.name ?: lists.first().name,
                    leading = { LucideIcon("list", null, size = 20.dp, tint = colors.secondary) },
                    onClick = { listMenu = true },
                    enabled = true,
                )
                DropdownMenu(expanded = listMenu, onDismissRequest = { listMenu = false }) {
                    lists.forEachIndexed { i, l ->
                        val current = (state.listId ?: lists.first().id) == l.id
                        DropdownMenuItem(
                            text = { Text(l.name) },
                            trailingIcon = if (current) ({ LucideIcon("check", "Selected", size = 20.dp) }) else null,
                            onClick = { listMenu = false; actions.pickList(if (i == 0) null else l.id) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun Picker(label: String, value: String, leading: @Composable () -> Unit, onClick: () -> Unit, enabled: Boolean) {
    val colors = TaskeniTheme.colors
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(16.dp),
        color = colors.raised,
        modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = "$label, $value"; role = Role.DropdownList },
    ) {
        Row(Modifier.padding(start = 10.dp, end = 10.dp, top = 6.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            leading()
            Spacer(Modifier.width(10.dp))
            Column {
                Text(label, style = MaterialTheme.typography.labelSmall, color = colors.secondary)
                Text(value, style = MaterialTheme.typography.bodyMedium, color = colors.ink, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 220.dp))
            }
            Spacer(Modifier.width(6.dp))
            LucideIcon("chevron-down", null, size = 16.dp, tint = colors.secondary)
        }
    }
}

@Composable
private fun KeepAdding(on: Boolean, onChange: (Boolean) -> Unit) {
    val colors = TaskeniTheme.colors
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .heightIn(min = 52.dp)
            .toggleable(value = on, role = Role.Switch, onValueChange = onChange)
            .padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text("Add another after this one", style = MaterialTheme.typography.bodyLarge, color = colors.ink, modifier = Modifier.weight(1f))
        Switch(checked = on, onCheckedChange = null)
    }
}
