package app.taskeni.android.feature.board

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.RowAction
import app.taskeni.android.designsystem.TaskRow
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.readable

/**
 * The List view: each list as a collapsible section of task rows (swipe for Done and Tomorrow,
 * long-press for Move to), an "Add task" row per list, then every done task in a collapsed Done section.
 */
@Composable
internal fun BoardListView(state: BoardUiState, actions: BoardActions, modifier: Modifier = Modifier) {
    val built = state.built
    var adding by rememberSaveable { mutableStateOf<String?>(null) }
    LazyColumn(
        modifier.fillMaxSize(),
        contentPadding = PaddingValues(top = 4.dp, bottom = 120.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (built.sections.isEmpty()) {
            item(key = "empty", contentType = "empty") { EmptyState("list", "No tasks yet", "Add a task with the + button.") }
        }
        built.sections.forEach { section ->
            val folded = section.id in state.folded
            item(key = "h-${section.id}", contentType = "header") {
                SectionToggle(section.title, section.rows.size, folded, Modifier.readable().fillMaxWidth()) { actions.toggleFold(section.id) }
            }
            if (!folded) {
                val addable = !section.isDone && section.listId != null
                if (section.rows.isEmpty() && addable) {
                    item(key = "e-${section.id}", contentType = "note") {
                        PanelNote("No tasks in this list yet.", panelShape(first = true, last = false), Modifier.readable().fillMaxWidth())
                    }
                }
                taskRows(section.rows, keyPrefix = section.id, state.today, built.lists, actions, lastIsEnd = !addable, showList = section.isDone)
                if (addable) {
                    item(key = "a-${section.id}", contentType = "add") {
                        AddTaskRow(
                            listName = section.title,
                            open = adding == section.listId,
                            onOpen = { adding = if (it) section.listId else null },
                            onAdd = { actions.addCard(section.listId!!, it) },
                            shape = panelShape(first = false, last = true),
                            modifier = Modifier.readable().fillMaxWidth(),
                        )
                    }
                }
            }
        }
    }
}

/** Rows of a panel: rounded at the top of the first and the bottom of the last. */
internal fun panelShape(first: Boolean, last: Boolean): Shape {
    val r = Metrics.rowRadius
    return RoundedCornerShape(topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp, bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp)
}

/** Task rows for the List and Calendar views. */
internal fun LazyListScope.taskRows(rows: List<CardUi>, keyPrefix: String, today: String, lists: List<ListRef>, actions: BoardActions, lastIsEnd: Boolean, showList: Boolean = true) {
    itemsIndexed(rows, key = { _, c -> "$keyPrefix-${c.id}" }, contentType = { _, _ -> "row" }) { i, card ->
        BoardTaskRow(card, today, lists, actions, panelShape(first = i == 0, last = lastIsEnd && i == rows.lastIndex), Modifier.readable().fillMaxWidth().animateItem(), showList)
    }
}

@Composable
internal fun BoardTaskRow(card: CardUi, today: String, lists: List<ListRef>, actions: BoardActions, shape: Shape, modifier: Modifier = Modifier, showList: Boolean = true) {
    // Inside a list's own section the list name would only repeat the header.
    val row = remember(card.row, showList) { if (showList) card.row else card.row.copy(detail = card.key.ifEmpty { null }) }
    val rowActions = remember(card.id, card.listId, card.pending, lists) {
        if (card.pending) emptyList()
        else buildList {
            add(RowAction("Open", "arrow-up-right") { actions.openTask(card.id) })
            lists.filter { it.id != card.listId }.forEach { l -> add(RowAction("Move to ${l.name}", "arrow-right") { actions.move(card.id, l.id, null) }) }
        }
    }
    Box(modifier.padding(horizontal = Metrics.gutter).clip(shape).graphicsLayer { alpha = if (card.pending) 0.6f else 1f }.handCursor(!card.pending)) {
        TaskRow(
            task = row,
            today = today,
            onClick = { if (!card.pending) actions.openTask(card.id) },
            onToggleDone = { actions.setDone(card.id, it) },
            onTomorrow = if (card.pending || card.done) null else ({ actions.dueTomorrow(card.id) }),
            actions = rowActions,
        )
    }
}

@Composable
internal fun SectionToggle(title: String, count: Int, folded: Boolean, modifier: Modifier = Modifier, onToggle: () -> Unit) {
    val colors = TaskeniTheme.colors
    val turn by animateFloatAsState(if (folded) -90f else 0f, MaterialTheme.motionScheme.fastSpatialSpec(), label = "chevron")
    Row(
        modifier
            .padding(horizontal = Metrics.gutter)
            .padding(top = 12.dp, bottom = 4.dp)
            .clip(RoundedCornerShape(12.dp))
            .handCursor()
            .clickable(role = Role.Button, onClickLabel = if (folded) "Show the tasks" else "Hide the tasks", onClick = onToggle)
            .heightIn(min = Metrics.touch)
            .padding(horizontal = 4.dp)
            .semantics(mergeDescendants = true) {
                heading()
                stateDescription = if (folded) "Collapsed" else "Expanded"
            },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LucideIcon("chevron-down", null, Modifier.rotate(turn), tint = colors.secondary, size = 18.dp)
        Spacer(Modifier.width(8.dp))
        Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = colors.ink, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
        Spacer(Modifier.width(8.dp))
        Text("$count", style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = "tnum"), color = colors.secondary)
        Spacer(Modifier.weight(1f))
    }
}

@Composable
internal fun PanelNote(text: String, shape: Shape, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    Box(
        modifier.padding(horizontal = Metrics.gutter).clip(shape).background(colors.surface).heightIn(min = 52.dp).padding(horizontal = Metrics.gutter, vertical = 14.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        Text(text, style = MaterialTheme.typography.bodyMedium, color = colors.tertiary)
    }
}

/** "Add task" at the end of a list's panel; open, Return adds and keeps the field (blur when empty closes it). */
@Composable
private fun AddTaskRow(listName: String, open: Boolean, onOpen: (Boolean) -> Unit, onAdd: (String) -> Unit, shape: Shape, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    Box(modifier.padding(horizontal = Metrics.gutter).clip(shape).background(colors.surface)) {
        if (!open) {
            Row(
                Modifier.fillMaxWidth().handCursor().clickable(role = Role.Button, onClickLabel = "Add a task to $listName") { onOpen(true) }.heightIn(min = 52.dp).padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LucideIcon("plus", null, tint = colors.secondary, size = 20.dp)
                Spacer(Modifier.width(16.dp))
                Text("Add task", style = MaterialTheme.typography.bodyLarge, color = colors.secondary)
            }
        } else {
            var text by rememberSaveable { mutableStateOf("") }
            val focus = remember { FocusRequester() }
            var focused by remember { mutableStateOf(false) }
            LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
            fun submit() {
                if (text.isBlank()) return
                onAdd(text)
                text = ""
            }
            TextField(
                value = text,
                onValueChange = { text = it.replace("\n", "") },
                placeholder = { Text("New task in $listName") },
                singleLine = true,
                leadingIcon = { LucideIcon("plus", null, tint = colors.secondary, size = 20.dp) },
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { submit() }),
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent,
                    focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent,
                ),
                textStyle = TaskeniTheme.type.taskName,
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(focus)
                    .onFocusChanged { f ->
                        if (focused && !f.isFocused && text.isBlank()) onOpen(false)
                        focused = f.isFocused
                    }
                    .onPreviewKeyEvent { e ->
                        if (e.type == KeyEventType.KeyDown && e.key == Key.Escape) { onOpen(false); true } else false
                    },
            )
        }
    }
}
