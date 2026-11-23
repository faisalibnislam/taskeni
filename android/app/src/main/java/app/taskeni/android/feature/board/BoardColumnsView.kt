package app.taskeni.android.feature.board

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableDefaults
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitLongPressOrCancellation
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.gestures.snapping.SnapPosition
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskeniTheme
import kotlinx.coroutines.isActive
import kotlin.math.roundToInt

// ---------------------------------------------------------------------------------------------
// Drag and drop

/** Where a visible card sits (window coordinates), for hit-testing drags. */
internal class CardSlot(var listId: String, var index: Int, var card: CardUi) {
    var rect: Rect = Rect.Zero
}

/** A visible column: its whole area and the scrolling cards area. */
internal class ColumnSlot(val listId: String, val state: LazyListState) {
    var index: Int = 0
    var rect: Rect = Rect.Zero
    var listRect: Rect = Rect.Zero
}

/**
 * The drag in progress on the Board view. Cards and columns register their positions as they lay out;
 * the board's own gesture picks a card up after a long press and asks this where it would land.
 * Positions are read in layout/draw lambdas, so moving the finger doesn't recompose the board.
 */
@Stable
internal class BoardDrag {
    val cards = HashMap<String, CardSlot>()
    val columns = HashMap<String, ColumnSlot>()
    var rootRect: Rect = Rect.Zero

    var card by mutableStateOf<CardUi?>(null)
        private set
    var fromList: String? = null
    var fromIndex: Int = -1
    /** The finger, in window coordinates. */
    var pointer by mutableStateOf(Offset.Zero)
    /** Where the finger holds the card. */
    var grab: Offset = Offset.Zero
    var cardWidth by mutableFloatStateOf(0f)
    var moved by mutableStateOf(false)
    var targetList by mutableStateOf<String?>(null)
        private set
    var targetIndex: Int? = null
        private set
    var lineY by mutableFloatStateOf(0f)
        private set
    var gapPx: Float = 0f

    fun cardAt(p: Offset): CardSlot? = cards.values.firstOrNull { slot ->
        slot.rect.contains(p) && columns[slot.listId]?.listRect?.contains(p) != false
    }

    fun start(slot: CardSlot, at: Offset) {
        card = slot.card
        fromList = slot.listId
        fromIndex = slot.index
        grab = at - slot.rect.topLeft
        cardWidth = slot.rect.width
        pointer = at
        moved = false
        targetList = slot.listId
        targetIndex = slot.index
        lineY = slot.rect.top
    }

    fun clear() {
        card = null
        moved = false
        targetList = null
        targetIndex = null
        fromList = null
    }

    /** Recomputes the drop list and index under the finger. */
    fun updateTarget() {
        val dragged = card ?: return
        val p = pointer
        val column = columns.values.minByOrNull { c ->
            when {
                p.x < c.rect.left -> c.rect.left - p.x
                p.x > c.rect.right -> p.x - c.rect.right
                else -> 0f
            }
        } ?: return
        val visible = cards.values
            .filter { it.listId == column.listId && it.card.id != dragged.id && !it.card.pending && it.rect.bottom > column.listRect.top && it.rect.top < column.listRect.bottom }
            .sortedBy { it.index }
        fun adjusted(i: Int) = if (fromList == column.listId && fromIndex in 0 until i) i - 1 else i
        val before = visible.firstOrNull { it.rect.center.y > p.y }
        when {
            before != null -> {
                targetIndex = adjusted(before.index)
                lineY = before.rect.top - gapPx / 2
            }
            visible.isNotEmpty() -> {
                val last = visible.last()
                targetIndex = adjusted(last.index) + 1
                lineY = last.rect.bottom + gapPx / 2
            }
            else -> {
                targetIndex = null
                lineY = column.listRect.top + gapPx
            }
        }
        targetList = column.listId
    }
}

// ---------------------------------------------------------------------------------------------
// The view

private sealed interface Naming {
    data object AddList : Naming
    data class Rename(val listId: String, val name: String) : Naming
}

/**
 * The Board view: lists as columns that scroll sideways (one column at a time, snapping, on phones;
 * several side by side on wide windows), cards you can drag within and between columns, and an
 * "Add a card" composer under each column.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun BoardColumnsView(state: BoardUiState, actions: BoardActions, modifier: Modifier = Modifier) {
    val built = state.built
    val drag = remember { BoardDrag() }
    var menuFor by remember { mutableStateOf<String?>(null) }
    var composerFor by rememberSaveable { mutableStateOf<String?>(null) }
    var naming by remember { mutableStateOf<Naming?>(null) }
    val haptics = LocalHapticFeedback.current
    val density = LocalDensity.current
    val currentActions by rememberUpdatedState(actions)

    BoxWithConstraints(modifier.fillMaxSize()) {
        val wide = maxWidth >= 600.dp
        val pad = if (wide) 24.dp else Metrics.gutter
        val gap = if (wide) 16.dp else 8.dp
        val columnWidth = if (wide) 300.dp else (maxWidth - pad - gap - 16.dp).coerceIn(240.dp, 480.dp)
        val rowState = rememberLazyListState()
        val fling = if (wide) ScrollableDefaults.flingBehavior() else rememberSnapFlingBehavior(rowState, SnapPosition.Start)
        drag.gapPx = with(density) { 8.dp.toPx() }

        // Auto-scroll while dragging near an edge: sideways (column by column on phones) and down a column.
        LaunchedEffect(drag.card != null) {
            if (drag.card == null) return@LaunchedEffect
            val zone = with(density) { 56.dp.toPx() }
            var edgeSince = 0L
            while (isActive && drag.card != null) {
                val now = withFrameNanos { it }
                if (drag.moved) {
                    val p = drag.pointer
                    val root = drag.rootRect
                    val dx = when {
                        p.x < root.left + zone -> -(1f - (p.x - root.left).coerceAtLeast(0f) / zone)
                        p.x > root.right - zone -> 1f - (root.right - p.x).coerceAtLeast(0f) / zone
                        else -> 0f
                    }
                    if (dx == 0f) edgeSince = 0L
                    else if (wide) rowState.scrollBy(dx * 18f)
                    else {
                        if (edgeSince == 0L) edgeSince = now
                        if (now - edgeSince > 450_000_000L) {
                            val next = (rowState.firstVisibleItemIndex + if (dx > 0) 1 else -1).coerceIn(0, built.columns.size)
                            rowState.animateScrollToItem(next)
                            edgeSince = 0L
                        }
                    }
                    drag.columns[drag.targetList]?.let { col ->
                        val r = col.listRect
                        val dy = when {
                            p.y < r.top + zone -> -(1f - (p.y - r.top).coerceAtLeast(0f) / zone)
                            p.y > r.bottom - zone -> 1f - (r.bottom - p.y).coerceAtLeast(0f) / zone
                            else -> 0f
                        }
                        if (dy != 0f) col.state.scrollBy(dy * 16f)
                    }
                    drag.updateTarget()
                }
            }
        }

        Box(
            Modifier
                .fillMaxSize()
                .onGloballyPositioned { c -> drag.rootRect = Rect(c.positionInWindow(), c.size.toSize()) }
                .pointerInput(drag) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        if (down.type == PointerType.Mouse && currentEvent.buttons.isSecondaryPressed) return@awaitEachGesture
                        val origin = drag.rootRect.topLeft
                        val slot = drag.cardAt(down.position + origin) ?: return@awaitEachGesture
                        if (slot.card.pending) return@awaitEachGesture
                        val long = awaitLongPressOrCancellation(down.id) ?: return@awaitEachGesture
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        drag.start(slot, long.position + origin)
                        val slop = viewConfiguration.touchSlop
                        var dropped = false
                        try {
                            while (true) {
                                val event = awaitPointerEvent(PointerEventPass.Initial)
                                val change = event.changes.firstOrNull { it.id == long.id } ?: break
                                if (!change.pressed) {
                                    change.consume()
                                    dropped = true
                                    break
                                }
                                if (!drag.moved && (change.position - long.position).getDistance() > slop) drag.moved = true
                                drag.pointer = change.position + origin
                                change.consume()
                                if (drag.moved) drag.updateTarget()
                            }
                        } finally {
                            val card = drag.card
                            val list = drag.targetList
                            val index = drag.targetIndex
                            val moved = drag.moved
                            drag.clear()
                            if (dropped && card != null) {
                                if (moved && list != null) {
                                    haptics.performHapticFeedback(HapticFeedbackType.GestureEnd)
                                    currentActions.move(card.id, list, index)
                                } else if (!moved) {
                                    menuFor = card.id
                                }
                            }
                        }
                    }
                },
        ) {
            LazyRow(
                state = rowState,
                flingBehavior = fling,
                contentPadding = PaddingValues(start = pad, end = pad, top = 4.dp, bottom = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(gap),
                modifier = Modifier.fillMaxSize(),
            ) {
                itemsIndexed(built.columns, key = { _, c -> c.id }, contentType = { _, _ -> "column" }) { i, column ->
                    BoardColumnView(
                        column = column,
                        index = i,
                        width = columnWidth,
                        lists = built.lists,
                        drag = drag,
                        menuFor = menuFor,
                        onMenu = { menuFor = it },
                        composing = composerFor == column.id,
                        onCompose = { composerFor = if (it) column.id else null },
                        onRename = { naming = Naming.Rename(column.id, column.name) },
                        actions = actions,
                    )
                }
                item(key = "add-list", contentType = "add-list") {
                    AddListGhost(columnWidth) { naming = Naming.AddList }
                }
            }

            // The card being dragged, under the finger, and where it would land.
            val dragged = drag.card
            if (dragged != null && drag.moved) {
                val col = drag.columns[drag.targetList]
                if (col != null) {
                    DropLine(
                        Modifier
                            .offset { IntOffset((col.listRect.left - drag.rootRect.left + 8.dp.toPx()).roundToInt(), (drag.lineY - drag.rootRect.top).roundToInt()) }
                            .width(with(density) { (col.listRect.width).toDp() } - 16.dp),
                    )
                }
            }
            if (dragged != null) {
                Surface(
                    shape = CardShape,
                    color = TaskeniTheme.colors.surface,
                    shadowElevation = 12.dp,
                    modifier = Modifier
                        .width(with(density) { drag.cardWidth.toDp() })
                        .graphicsLayer {
                            val p = drag.pointer - drag.grab - drag.rootRect.topLeft
                            translationX = p.x
                            translationY = p.y
                            rotationZ = -1.4f
                            scaleX = 1.02f
                            scaleY = 1.02f
                        },
                ) { BoardCardBody(dragged) }
            }
        }
    }

    when (val n = naming) {
        Naming.AddList -> NameDialog("New list", "List name", "Add list", onDismiss = { naming = null }) { actions.addList(it); naming = null }
        is Naming.Rename -> NameDialog("Rename list", "List name", "Rename", initial = n.name, onDismiss = { naming = null }) { actions.renameList(n.listId, it); naming = null }
        null -> Unit
    }
}

@Composable
private fun BoardColumnView(
    column: BoardColumn,
    index: Int,
    width: Dp,
    lists: List<ListRef>,
    drag: BoardDrag,
    menuFor: String?,
    onMenu: (String?) -> Unit,
    composing: Boolean,
    onCompose: (Boolean) -> Unit,
    onRename: () -> Unit,
    actions: BoardActions,
) {
    val colors = TaskeniTheme.colors
    val listState = rememberLazyListState()
    val slot = remember(column.id) { ColumnSlot(column.id, listState) }
    slot.index = index
    DisposableEffect(column.id) {
        drag.columns[column.id] = slot
        onDispose { if (drag.columns[column.id] === slot) drag.columns.remove(column.id) }
    }
    val targeted = drag.card != null && drag.moved && drag.targetList == column.id
    var headerMenu by remember { mutableStateOf(false) }

    Column(
        Modifier
            .width(width)
            .onGloballyPositioned { c -> slot.rect = Rect(c.positionInWindow(), c.size.toSize()) }
            .clip(RoundedCornerShape(Metrics.cardRadius))
            .background(if (targeted) colors.raised else colors.sunken)
            .then(if (targeted) Modifier.border(BorderStroke(2.dp, colors.ink.copy(alpha = 0.4f)), RoundedCornerShape(Metrics.cardRadius)) else Modifier),
    ) {
        // Header: name, count (or count/WIP limit), completion marker, add and options.
        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(
                Modifier.weight(1f).semantics(mergeDescendants = true) {
                    heading()
                    contentDescription = buildString {
                        append(column.name)
                        append(", ")
                        append(if (column.cards.size == 1) "1 task" else "${column.cards.size} tasks")
                        if (column.wipLimit != null) append(", limit ${column.wipLimit}")
                        if (column.overLimit) append(", over the limit")
                        if (column.completes) append(", completes tasks moved here")
                    }
                },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(column.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = colors.ink, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                Spacer(Modifier.width(8.dp))
                Text(
                    column.countText,
                    style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = "tnum"),
                    color = if (column.overLimit) colors.danger else colors.secondary,
                    fontWeight = if (column.overLimit) FontWeight.SemiBold else FontWeight.Normal,
                )
                if (column.overLimit) {
                    Spacer(Modifier.width(4.dp))
                    LucideIcon("triangle-alert", null, tint = colors.danger, size = 14.dp)
                }
                if (column.completes) {
                    Spacer(Modifier.width(6.dp))
                    LucideIcon("circle-check", null, tint = colors.success, size = 14.dp)
                }
            }
            IconButton(onClick = { onCompose(true) }) { LucideIcon("plus", "Add a task to ${column.name}", tint = colors.secondary, size = 20.dp) }
            Box {
                IconButton(onClick = { headerMenu = true }) { LucideIcon("ellipsis", "${column.name} options", tint = colors.secondary, size = 20.dp) }
                DropdownMenu(expanded = headerMenu, onDismissRequest = { headerMenu = false }) {
                    DropdownMenuItem(text = { Text("Add a task") }, leadingIcon = { LucideIcon("plus", null, size = 20.dp) }, onClick = { headerMenu = false; onCompose(true) })
                    DropdownMenuItem(text = { Text("Rename list") }, leadingIcon = { LucideIcon("pencil", null, size = 20.dp) }, onClick = { headerMenu = false; onRename() })
                }
            }
        }

        LazyColumn(
            state = listState,
            modifier = Modifier
                .weight(1f, fill = false)
                .onGloballyPositioned { c -> slot.listRect = Rect(c.positionInWindow(), c.size.toSize()) },
            contentPadding = PaddingValues(start = 8.dp, end = 8.dp, bottom = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (column.cards.isEmpty()) {
                item(key = "empty", contentType = "empty") { EmptyColumn() }
            }
            itemsIndexed(column.cards, key = { _, c -> c.id }, contentType = { _, _ -> "card" }) { i, card ->
                BoardCardItem(
                    card = card,
                    index = i,
                    column = column,
                    lists = lists,
                    drag = drag,
                    menuOpen = menuFor == card.id,
                    onMenu = onMenu,
                    actions = actions,
                    modifier = Modifier.animateItem(),
                )
            }
        }

        Composer(column, composing, onCompose, actions)
    }
}

@Composable
private fun BoardCardItem(
    card: CardUi,
    index: Int,
    column: BoardColumn,
    lists: List<ListRef>,
    drag: BoardDrag,
    menuOpen: Boolean,
    onMenu: (String?) -> Unit,
    actions: BoardActions,
    modifier: Modifier = Modifier,
) {
    val colors = TaskeniTheme.colors
    val slot = remember(card.id) { CardSlot(column.id, index, card) }
    slot.listId = column.id
    slot.index = index
    slot.card = card
    DisposableEffect(card.id) {
        drag.cards[card.id] = slot
        onDispose { if (drag.cards[card.id] === slot) drag.cards.remove(card.id) }
    }
    val lifted = drag.card?.id == card.id
    val menu = remember(card.id, card.done, column.id, index, column.cards.size, lists) { cardMenu(card, column, index, lists, actions) }
    val a11y = remember(menu) { menu.map { m -> CustomAccessibilityAction(m.label) { m.run(); true } } }

    Box(modifier) {
        Surface(
            shape = CardShape,
            color = colors.surface,
            modifier = Modifier
                .fillMaxWidth()
                .onGloballyPositioned { c -> slot.rect = Rect(c.positionInWindow(), c.size.toSize()) }
                .graphicsLayer { alpha = if (lifted) 0.35f else if (card.pending) 0.6f else 1f }
                .pointerInput(card.id) {
                    awaitPointerEventScope {
                        while (true) {
                            val e = awaitPointerEvent()
                            if (e.type == PointerEventType.Press && e.buttons.isSecondaryPressed && !card.pending) onMenu(card.id)
                        }
                    }
                }
                .clip(CardShape)
                .clickable(enabled = !card.pending, onClickLabel = "Open") { actions.openTask(card.id) }
                .semantics(mergeDescendants = true) {
                    contentDescription = card.spoken
                    if (!card.pending) customActions = a11y
                },
        ) { BoardCardBody(card) }
        DropdownMenu(expanded = menuOpen, onDismissRequest = { onMenu(null) }) {
            DropdownMenuItem(text = { Text("Open") }, leadingIcon = { LucideIcon("arrow-up-right", null, size = 20.dp) }, onClick = { onMenu(null); actions.openTask(card.id) })
            menu.forEachIndexed { i, m ->
                if (i == 1) HorizontalDivider()
                DropdownMenuItem(text = { Text(m.label) }, leadingIcon = { LucideIcon(m.icon, null, size = 20.dp) }, onClick = { onMenu(null); m.run() })
            }
        }
    }
}

/** One entry of a card's menu and TalkBack actions. */
internal data class CardMenuItem(val label: String, val icon: String, val run: () -> Unit)

/** Mark done, Move to each other list, Move to top/bottom: the long-press menu and TalkBack actions. */
private fun cardMenu(card: CardUi, column: BoardColumn, index: Int, lists: List<ListRef>, actions: BoardActions): List<CardMenuItem> = buildList {
    add(CardMenuItem(if (card.done) "Mark as not done" else "Mark as done", if (card.done) "rotate-ccw" else "circle-check") { actions.setDone(card.id, !card.done) })
    lists.filter { it.id != column.id }.forEach { l -> add(CardMenuItem("Move to ${l.name}", "arrow-right") { actions.move(card.id, l.id, null) }) }
    val real = column.cards.count { !it.pending }
    if (index > 0) add(CardMenuItem("Move to top", "arrow-up") { actions.move(card.id, column.id, 0) })
    if (index < real - 1) add(CardMenuItem("Move to bottom", "chevron-down") { actions.move(card.id, column.id, null) })
}

@Composable
private fun EmptyColumn() {
    val colors = TaskeniTheme.colors
    val stroke = with(LocalDensity.current) { Stroke(width = 1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))) }
    val radius = with(LocalDensity.current) { Metrics.rowRadius.toPx() }
    Box(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 72.dp)
            .drawBehind { drawRoundRect(colors.separator, style = stroke, cornerRadius = CornerRadius(radius)) }
            .padding(16.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text("No tasks yet", style = MaterialTheme.typography.bodyMedium, color = colors.tertiary)
    }
}

/** "Add a card" at the bottom of a column; open, it adds each line and stays open (Escape or Cancel closes). */
@Composable
private fun Composer(column: BoardColumn, open: Boolean, onOpen: (Boolean) -> Unit, actions: BoardActions) {
    val colors = TaskeniTheme.colors
    if (!open) {
        TextButton(
            onClick = { onOpen(true) },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp).padding(bottom = 8.dp).semantics { onClick(label = "Add a card to ${column.name}") { onOpen(true); true } },
        ) {
            LucideIcon("plus", null, tint = colors.secondary, size = 18.dp)
            Spacer(Modifier.width(8.dp))
            Text("Add a card", color = colors.secondary, modifier = Modifier.weight(1f))
        }
        return
    }
    var text by rememberSaveable(column.id) { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    fun submit() {
        if (text.isBlank()) return
        actions.addCard(column.id, text)
        text = ""
    }
    Column(Modifier.fillMaxWidth().padding(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        OutlinedTextField(
            value = text,
            onValueChange = { v -> if (v.endsWith("\n")) { text = v.trimEnd('\n'); submit() } else text = v },
            placeholder = { Text("Task name") },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { submit() }),
            shape = RoundedCornerShape(Metrics.rowRadius),
            maxLines = 4,
            modifier = Modifier
                .fillMaxWidth()
                .focusRequester(focus)
                .onPreviewKeyEvent { e ->
                    if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                    when {
                        e.key == Key.Escape -> { onOpen(false); true }
                        (e.key == Key.Enter || e.key == Key.NumPadEnter) && !e.isShiftPressed -> { submit(); true }
                        else -> false
                    }
                },
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Button(onClick = { submit() }, enabled = text.isNotBlank()) { Text("Add task") }
            TextButton(onClick = { text = ""; onOpen(false) }) { Text("Cancel") }
        }
    }
}

@Composable
private fun AddListGhost(width: Dp, onClick: () -> Unit) {
    val colors = TaskeniTheme.colors
    Row(
        Modifier
            .width(width)
            .heightIn(min = 52.dp)
            .clip(RoundedCornerShape(Metrics.cardRadius))
            .background(colors.sunken.copy(alpha = 0.5f))
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LucideIcon("plus", null, tint = colors.secondary, size = 18.dp)
        Spacer(Modifier.width(8.dp))
        Text("Add another list", style = MaterialTheme.typography.labelLarge, color = colors.secondary)
    }
}
