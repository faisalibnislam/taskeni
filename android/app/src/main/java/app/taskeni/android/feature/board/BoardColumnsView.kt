package app.taskeni.android.feature.board

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.draganddrop.dragAndDropTarget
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
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draganddrop.DragAndDropEvent
import androidx.compose.ui.draganddrop.DragAndDropTarget
import androidx.compose.ui.draganddrop.mimeTypes
import androidx.compose.ui.draganddrop.toAndroidDragEvent
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.AwaitPointerEventScope
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onPlaced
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

/** Where a node sits in the window now, or nothing when it isn't laid out. */
internal fun LayoutCoordinates?.windowRect(): Rect =
    if (this == null || !isAttached) Rect.Zero else Rect(positionInWindow(), size.toSize())

/**
 * A visible card, for hit-testing drags. Only its layout coordinates are kept (set on placement);
 * the rectangle is worked out when a drag asks, so scrolling a column does no per-card work.
 */
internal class CardSlot(var listId: String, var index: Int, var card: CardUi) {
    var coords: LayoutCoordinates? = null
    val rect: Rect get() = coords.windowRect()
}

/** A visible column: its whole area and the scrolling cards area. */
internal class ColumnSlot(val listId: String, val state: LazyListState) {
    var index: Int = 0
    var coords: LayoutCoordinates? = null
    var listCoords: LayoutCoordinates? = null
    val rect: Rect get() = coords.windowRect()
    val listRect: Rect get() = listCoords.windowRect()
}

/**
 * The drag in progress on the Board view. Cards and columns register where they are as they lay out;
 * the board's own gesture picks a card up (a long press on touch, press-and-move with a mouse) and asks
 * this where it would land. Positions are read in layout/draw lambdas, so moving the pointer doesn't
 * recompose the board.
 */
@Stable
internal class BoardDrag {
    val cards = HashMap<String, CardSlot>()
    val columns = HashMap<String, ColumnSlot>()
    var rootCoords: LayoutCoordinates? = null
    val rootRect: Rect get() = rootCoords.windowRect()

    var card by mutableStateOf<CardUi?>(null)
        private set
    var fromList: String? = null
    var fromIndex: Int = -1
    /** The pointer, in window coordinates. */
    var pointer by mutableStateOf(Offset.Zero)
    /** Where the pointer holds the card. */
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
    /** The column text from another app is being dragged over. */
    var externalOver by mutableStateOf<String?>(null)

    /** Whether [listId] is where the card (or dropped text) would land: read in draw, not composition. */
    fun isTarget(listId: String): Boolean = (card != null && moved && targetList == listId) || externalOver == listId

    fun cardAt(p: Offset): CardSlot? = cards.values.firstOrNull { slot ->
        slot.rect.contains(p) && columns[slot.listId]?.listRect?.contains(p) != false
    }

    fun start(slot: CardSlot, at: Offset) {
        val r = slot.rect
        card = slot.card
        fromList = slot.listId
        fromIndex = slot.index
        grab = at - r.topLeft
        cardWidth = r.width
        pointer = at
        moved = false
        targetList = slot.listId
        targetIndex = slot.index
        lineY = r.top
    }

    fun clear() {
        card = null
        moved = false
        targetList = null
        targetIndex = null
        fromList = null
    }

    /** Recomputes the drop list and index under the pointer. */
    fun updateTarget() {
        val dragged = card ?: return
        val p = pointer
        val column = columns.values.minByOrNull { c ->
            val r = c.rect
            when {
                p.x < r.left -> r.left - p.x
                p.x > r.right -> p.x - r.right
                else -> 0f
            }
        } ?: return
        val listRect = column.listRect
        val visible = cards.values
            .asSequence()
            .filter { it.listId == column.listId && it.card.id != dragged.id && !it.card.pending }
            .map { it to it.rect }
            .filter { (_, r) -> r.bottom > listRect.top && r.top < listRect.bottom }
            .sortedBy { it.first.index }
            .toList()
        fun adjusted(i: Int) = if (fromList == column.listId && fromIndex in 0 until i) i - 1 else i
        val before = visible.firstOrNull { (_, r) -> r.center.y > p.y }
        when {
            before != null -> {
                targetIndex = adjusted(before.first.index)
                lineY = before.second.top - gapPx / 2
            }
            visible.isNotEmpty() -> {
                val last = visible.last()
                targetIndex = adjusted(last.first.index) + 1
                lineY = last.second.bottom + gapPx / 2
            }
            else -> {
                targetIndex = null
                lineY = listRect.top + gapPx
            }
        }
        targetList = column.listId
    }
}

/** Text dropped from another app (or a link): one new card per non-blank line, at most 25. */
internal fun droppedTitles(text: String): List<String> =
    text.lineSequence().map { it.trim() }.filter { it.isNotEmpty() }.map { it.take(500) }.take(25).toList()

/** Waits for a mouse press to move past touch slop: then it picks the card up straight away. */
private suspend fun AwaitPointerEventScope.awaitMouseDrag(down: PointerInputChange): PointerInputChange? {
    val slop = viewConfiguration.touchSlop
    while (true) {
        val event = awaitPointerEvent(PointerEventPass.Initial)
        val change = event.changes.firstOrNull { it.id == down.id } ?: return null
        if (!change.pressed) return null
        if ((change.position - down.position).getDistance() > slop) {
            change.consume()
            return change
        }
    }
}

// ---------------------------------------------------------------------------------------------
// The view

private sealed interface Naming {
    data object AddList : Naming
    data class Rename(val listId: String, val name: String) : Naming
}

/** Keeps the New list / Rename list dialog open across rotation, folding and window resizes. */
private val NamingSaver = Saver<Naming?, List<String>>(
    save = { n ->
        when (n) {
            Naming.AddList -> listOf("add")
            is Naming.Rename -> listOf("rename", n.listId, n.name)
            null -> emptyList()
        }
    },
    restore = { v ->
        when (v.firstOrNull()) {
            "add" -> Naming.AddList
            "rename" -> Naming.Rename(v[1], v[2])
            else -> null
        }
    },
)

/**
 * How wide a column is: one at a time on phones, as many 280–360 dp columns as fit on wide windows.
 * Larger text widens them (up to 1.6×), so cards don't turn into a word per line at 200%.
 */
internal fun columnWidth(available: Dp, pad: Dp, gap: Dp, wide: Boolean, count: Int, fontScale: Float = 1f): Dp {
    if (!wide) return (available - pad - gap - 16.dp).coerceIn(240.dp, 480.dp)
    val scale = fontScale.coerceIn(1f, 1.6f)
    val min = 280.dp * scale
    val max = 360.dp * scale
    val inner = available - pad * 2
    val fit = ((inner + gap) / (min + gap)).toInt().coerceIn(1, maxOf(1, count + 1))
    return ((inner - gap * (fit - 1)) / fit).coerceIn(min, max)
}

/**
 * The Board view: lists as columns that scroll sideways (one column at a time, snapping, on phones;
 * several side by side on wide windows), cards you can drag within and between columns (or move with
 * Ctrl+Shift+arrows), text dropped from other apps as new cards, and an "Add a card" composer under
 * each column.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun BoardColumnsView(state: BoardUiState, actions: BoardActions, modifier: Modifier = Modifier) {
    val built = state.built
    val drag = remember { BoardDrag() }
    var menuFor by rememberSaveable { mutableStateOf<String?>(null) }
    var composerFor by rememberSaveable { mutableStateOf<String?>(null) }
    var naming by rememberSaveable(stateSaver = NamingSaver) { mutableStateOf<Naming?>(null) }
    val haptics = LocalHapticFeedback.current
    val density = LocalDensity.current
    val currentActions by rememberUpdatedState(actions)
    // Saveable, so the sideways scroll survives rotation, folding and resizing.
    val rowState = rememberLazyListState()

    BoxWithConstraints(modifier.fillMaxSize()) {
        val wide = maxWidth >= 600.dp
        val pad = if (wide) 24.dp else Metrics.gutter
        val gap = if (wide) 16.dp else 8.dp
        val width = columnWidth(maxWidth, pad, gap, wide, built.columns.size, density.fontScale)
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
                .onPlaced { c -> drag.rootCoords = c }
                .grabbingCursor(drag.card != null && drag.moved)
                .pointerInput(drag) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        val origin = drag.rootRect.topLeft
                        val slot = drag.cardAt(down.position + origin)
                        val mouse = down.type == PointerType.Mouse
                        if (mouse && currentEvent.buttons.isSecondaryPressed) {
                            // Right-click: the card's menu.
                            if (slot != null && !slot.card.pending) menuFor = slot.card.id
                            return@awaitEachGesture
                        }
                        if (slot == null || slot.card.pending) return@awaitEachGesture
                        // A mouse picks the card up as soon as it moves; touch needs a long press.
                        val start = (if (mouse) awaitMouseDrag(down) else awaitLongPressOrCancellation(down.id)) ?: return@awaitEachGesture
                        if (!mouse) haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        drag.start(slot, start.position + origin)
                        if (mouse) {
                            drag.moved = true
                            drag.updateTarget()
                        }
                        val slop = viewConfiguration.touchSlop
                        var dropped = false
                        try {
                            while (true) {
                                val event = awaitPointerEvent(PointerEventPass.Initial)
                                val change = event.changes.firstOrNull { it.id == start.id } ?: break
                                if (!change.pressed) {
                                    change.consume()
                                    dropped = true
                                    break
                                }
                                if (!drag.moved && (change.position - start.position).getDistance() > slop) drag.moved = true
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
                        width = width,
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
                    AddListGhost(width) { naming = Naming.AddList }
                }
            }

            // The card being dragged, under the pointer, and where it would land.
            val dragged = drag.card
            if (dragged != null && drag.moved) {
                val col = drag.columns[drag.targetList]
                if (col != null) {
                    DropLine(
                        Modifier
                            .offset {
                                val root = drag.rootRect
                                IntOffset((col.listRect.left - root.left + 8.dp.toPx()).roundToInt(), (drag.lineY - root.top).roundToInt())
                            }
                            .width(with(density) { col.listRect.width.toDp() } - 16.dp),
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
    var headerMenu by rememberSaveable { mutableStateOf(false) }
    val currentActions by rememberUpdatedState(actions)
    // Text (or a link) dragged in from another app becomes cards at the bottom of this column.
    val textDrop = remember(column.id, drag) {
        object : DragAndDropTarget {
            override fun onEntered(event: DragAndDropEvent) { drag.externalOver = column.id }
            override fun onExited(event: DragAndDropEvent) { if (drag.externalOver == column.id) drag.externalOver = null }
            override fun onEnded(event: DragAndDropEvent) { if (drag.externalOver == column.id) drag.externalOver = null }
            override fun onDrop(event: DragAndDropEvent): Boolean {
                drag.externalOver = null
                val clip = event.toAndroidDragEvent().clipData ?: return false
                val text = (0 until clip.itemCount).joinToString("\n") { i ->
                    val item = clip.getItemAt(i)
                    item.text?.toString() ?: item.uri?.toString().orEmpty()
                }
                val titles = droppedTitles(text)
                titles.forEach { currentActions.addCard(column.id, it) }
                return titles.isNotEmpty()
            }
        }
    }
    val radius = Metrics.cardRadius
    val shape = RoundedCornerShape(radius)

    Column(
        Modifier
            .width(width)
            .onPlaced { c -> slot.coords = c }
            .dragAndDropTarget(shouldStartDragAndDrop = { e -> e.mimeTypes().any { it.startsWith("text/") } }, target = textDrop)
            .clip(shape)
            // Highlighted while it's where a card or dropped text would land (read in draw only).
            .drawBehind {
                val on = drag.isTarget(column.id)
                drawRect(if (on) colors.raised else colors.sunken)
                if (on) {
                    val w = 2.dp.toPx()
                    drawRoundRect(
                        colors.ink.copy(alpha = 0.4f),
                        topLeft = Offset(w / 2, w / 2),
                        size = Size(size.width - w, size.height - w),
                        cornerRadius = CornerRadius(radius.toPx() - w / 2),
                        style = Stroke(w),
                    )
                }
            },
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
            TipIconButton("Add a task", onClick = { onCompose(true) }) { LucideIcon("plus", "Add a task to ${column.name}", tint = colors.secondary, size = 20.dp) }
            Box {
                TipIconButton("List options", onClick = { headerMenu = true }) { LucideIcon("ellipsis", "${column.name} options", tint = colors.secondary, size = 20.dp) }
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
                .onPlaced { c -> slot.listCoords = c },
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

    Box(modifier) {
        Surface(
            shape = CardShape,
            color = colors.surface,
            modifier = Modifier
                .fillMaxWidth()
                .onPlaced { c -> slot.coords = c }
                // The lifted card fades in place; read in draw so starting a drag doesn't recompose every card.
                .graphicsLayer { alpha = if (drag.card?.id == card.id) 0.35f else if (card.pending) 0.6f else 1f }
                .clip(CardShape)
                .handCursor(!card.pending)
                .onKeyEvent { e -> !card.pending && cardKey(e, card, index, column, lists, actions, onMenu) }
                .clickable(enabled = !card.pending, onClickLabel = "Open") { actions.openTask(card.id) }
                .semantics(mergeDescendants = true) {
                    contentDescription = card.spoken
                    // Built only when accessibility asks, not for every card on every pass.
                    if (!card.pending) customActions = cardMenu(card, column, index, lists, actions).map { m -> CustomAccessibilityAction(m.label) { m.run(); true } }
                },
        ) { BoardCardBody(card) }
        if (menuOpen) {
            val menu = remember(card, column, index, lists) { cardMenu(card, column, index, lists, actions) }
            DropdownMenu(expanded = true, onDismissRequest = { onMenu(null) }) {
                DropdownMenuItem(text = { Text("Open") }, leadingIcon = { LucideIcon("arrow-up-right", null, size = 20.dp) }, onClick = { onMenu(null); actions.openTask(card.id) })
                menu.forEachIndexed { i, m ->
                    if (i == 1) HorizontalDivider()
                    DropdownMenuItem(text = { Text(m.label) }, leadingIcon = { LucideIcon(m.icon, null, size = 20.dp) }, onClick = { onMenu(null); m.run() })
                }
            }
        }
    }
}

/**
 * Keys on a focused card: Ctrl+Shift+Left/Right moves it to the previous/next list, Ctrl+Shift+Up/Down
 * moves it up or down its list, Shift+F10 or the Menu key opens its menu (Enter opens it, via click).
 */
private fun cardKey(e: KeyEvent, card: CardUi, index: Int, column: BoardColumn, lists: List<ListRef>, actions: BoardActions, onMenu: (String?) -> Unit): Boolean {
    if (e.type != KeyEventType.KeyDown) return false
    if (e.key == Key.Menu || (e.key == Key.F10 && e.isShiftPressed)) { onMenu(card.id); return true }
    if (!(e.isCtrlPressed && e.isShiftPressed)) return false
    val here = lists.indexOfFirst { it.id == column.id }
    val real = column.cards.count { !it.pending }
    when (e.key) {
        Key.DirectionLeft -> lists.getOrNull(here - 1)?.let { actions.move(card.id, it.id, null) }
        Key.DirectionRight -> lists.getOrNull(here + 1)?.let { actions.move(card.id, it.id, null) }
        Key.DirectionUp -> if (index > 0) actions.move(card.id, column.id, index - 1)
        Key.DirectionDown -> if (index < real - 1) actions.move(card.id, column.id, index + 1)
        else -> return false
    }
    return true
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
    Box(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 72.dp)
            .drawBehind {
                val stroke = Stroke(width = 1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx())))
                drawRoundRect(colors.separator, style = stroke, cornerRadius = CornerRadius(Metrics.rowRadius.toPx()))
            }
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
            modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp).padding(bottom = 8.dp).handCursor()
                .semantics { onClick(label = "Add a card to ${column.name}") { onOpen(true); true } },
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
            .handCursor()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LucideIcon("plus", null, tint = colors.secondary, size = 18.dp)
        Spacer(Modifier.width(8.dp))
        Text("Add another list", style = MaterialTheme.typography.labelLarge, color = colors.secondary)
    }
}
