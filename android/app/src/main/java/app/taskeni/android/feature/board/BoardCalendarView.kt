package app.taskeni.android.feature.board

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.togetherWith
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskeniCard
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.readable

/**
 * The Calendar view: a month (weeks start on Monday) with each day's tasks as dots (titles inside the
 * cells on wide windows), the chosen day's tasks below, then the open tasks with no due date. Swipe the
 * month or use the arrows; Today comes back to this month.
 */
@Composable
internal fun BoardCalendarView(state: BoardUiState, actions: BoardActions, modifier: Modifier = Modifier) {
    val cal = state.calendar ?: return
    var addingOn by rememberSaveable { mutableStateOf<String?>(null) }
    val firstList = state.built.lists.firstOrNull()
    BoxWithConstraints(modifier.fillMaxSize()) {
        val roomy = maxWidth >= 700.dp
        val monthWidth = if (roomy) Modifier.widthIn(max = 1100.dp).fillMaxWidth() else Modifier.readable().fillMaxWidth()
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(top = 4.dp, bottom = 120.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            item(key = "month", contentType = "month") {
                MonthCard(cal, roomy, actions, monthWidth.padding(horizontal = if (roomy) 24.dp else Metrics.gutter))
            }
            item(key = "day", contentType = "day-header") {
                DayHeader(cal.selectedTitle, canAdd = firstList != null, onAdd = { addingOn = cal.selected }, modifier = Modifier.readable().fillMaxWidth())
            }
            if (cal.selectedTasks.isEmpty()) {
                item(key = "nothing", contentType = "note") {
                    PanelNote("Nothing due this day.", panelShape(first = true, last = true), Modifier.readable().fillMaxWidth())
                }
            } else {
                taskRows(cal.selectedTasks, "d", state.today, state.built.lists, actions, lastIsEnd = true)
            }
            if (cal.undated.isNotEmpty()) {
                val folded = ListSection.UNDATED_SECTION in state.folded
                item(key = "undated", contentType = "header") {
                    SectionToggle("No due date", cal.undated.size, folded, Modifier.readable().fillMaxWidth()) { actions.toggleFold(ListSection.UNDATED_SECTION) }
                }
                if (!folded) taskRows(cal.undated, "u", state.today, state.built.lists, actions, lastIsEnd = true)
            }
        }
    }
    val day = addingOn
    if (day != null && firstList != null) {
        val title = cal.selectedTitle
        NameDialog("New task on $title", "Task name", "Add", onDismiss = { addingOn = null }) {
            actions.addCard(firstList.id, it, due = day)
            addingOn = null
        }
    }
}

@Composable
private fun MonthCard(cal: CalendarModel, roomy: Boolean, actions: BoardActions, modifier: Modifier) {
    val colors = TaskeniTheme.colors
    val swipe = with(LocalDensity.current) { 40.dp.toPx() }
    var direction by remember { mutableIntStateOf(1) }
    TaskeniCard(modifier) {
        Column(Modifier.padding(12.dp)) {
            Row(Modifier.fillMaxWidth().padding(start = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    cal.title,
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.SemiBold,
                    color = colors.ink,
                    modifier = Modifier.weight(1f).semantics { heading(); liveRegion = LiveRegionMode.Polite },
                )
                if (!cal.isCurrentMonth) TextButton(onClick = { direction = 0; actions.goToToday() }) { Text("Today") }
                TipIconButton("Previous month (Page Up)", onClick = { direction = -1; actions.shiftMonth(-1) }) { LucideIcon("chevron-left", "Previous month") }
                TipIconButton("Next month (Page Down)", onClick = { direction = 1; actions.shiftMonth(1) }) { LucideIcon("chevron-right", "Next month") }
            }
            Row(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 4.dp).clearAndSetSemantics { }) {
                (if (roomy) cal.weekdaysShort else cal.weekdays).forEach { w ->
                    Text(w, Modifier.weight(1f).padding(start = if (roomy) 8.dp else 0.dp), style = MaterialTheme.typography.labelMedium, color = colors.tertiary, textAlign = if (roomy) TextAlign.Start else TextAlign.Center,
                        maxLines = 1)
                }
            }
            AnimatedContent(
                targetState = cal,
                contentKey = { it.month },
                transitionSpec = {
                    val d = direction
                    if (d == 0) fadeIn() togetherWith fadeOut()
                    else (slideInHorizontally { w -> w * d / 3 } + fadeIn()) togetherWith (slideOutHorizontally { w -> -w * d / 3 } + fadeOut())
                },
                label = "month",
                modifier = Modifier.pointerInput(Unit) {
                    var total = 0f
                    detectHorizontalDragGestures(
                        onDragStart = { total = 0f },
                        onDragEnd = {
                            if (total <= -swipe) { direction = 1; actions.shiftMonth(1) } else if (total >= swipe) { direction = -1; actions.shiftMonth(-1) }
                        },
                    ) { change, dx -> total += dx; change.consume() }
                },
            ) { model ->
                Column(verticalArrangement = Arrangement.spacedBy(if (roomy) 4.dp else 2.dp)) {
                    model.weeks.forEach { week ->
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(if (roomy) 4.dp else 0.dp)) {
                            week.forEach { cell ->
                                Box(Modifier.weight(1f)) {
                                    if (cell != null) {
                                        if (roomy) RoomyDay(cell, actions) else CompactDay(cell, actions)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** A day on phones: the number, and up to three dots for its tasks (danger when the day is overdue). */
@Composable
private fun CompactDay(cell: DayCell, actions: BoardActions) {
    val colors = TaskeniTheme.colors
    Column(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clip(RoundedCornerShape(12.dp))
            .handCursor()
            .clickable(role = Role.Button) { actions.selectDay(cell.iso) }
            .semantics(mergeDescendants = true) { contentDescription = cell.spoken; selected = cell.isSelected }
            .padding(vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        DayNumber(cell, 32)
        Spacer(Modifier.size(3.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp), modifier = Modifier.heightIn(min = 5.dp)) {
            cell.tasks.take(3).forEach { t ->
                val c = when {
                    t.done -> colors.tertiary.copy(alpha = 0.45f)
                    cell.overdue -> colors.danger
                    else -> colors.secondary
                }
                Box(Modifier.size(5.dp).clip(CircleShape).background(c))
            }
        }
    }
}

/** A day on wide windows: the number and up to three task names (tap one to open it). */
@Composable
private fun RoomyDay(cell: DayCell, actions: BoardActions) {
    val colors = TaskeniTheme.colors
    Column(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 104.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(if (cell.isSelected) colors.raised else colors.surface)
            .border(1.dp, if (cell.isSelected) colors.ink.copy(alpha = 0.35f) else colors.separator, RoundedCornerShape(12.dp))
            .handCursor()
            .clickable(role = Role.Button) { actions.selectDay(cell.iso) }
            .semantics { contentDescription = cell.spoken; selected = cell.isSelected }
            .padding(6.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            DayNumber(cell, 26)
            if (cell.overdue) {
                Spacer(Modifier.width(4.dp))
                LucideIcon("triangle-alert", null, tint = colors.danger, size = 12.dp)
            }
        }
        cell.tasks.take(3).forEach { t ->
            Text(
                t.title,
                style = MaterialTheme.typography.labelSmall,
                color = if (t.done) colors.tertiary else colors.ink,
                textDecoration = if (t.done) TextDecoration.LineThrough else null,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(6.dp))
                    .background(if (cell.overdue && !t.done) colors.dangerFill else if (cell.isSelected) colors.surface else colors.raised)
                    .handCursor(!t.pending)
                    .clickable(enabled = !t.pending, onClickLabel = "Open") { actions.openTask(t.id) }
                    .semantics { contentDescription = t.spoken }
                    .padding(horizontal = 6.dp, vertical = 3.dp),
            )
        }
        if (cell.tasks.size > 3) {
            Text("+${cell.tasks.size - 3} more", style = MaterialTheme.typography.labelSmall, color = colors.secondary, modifier = Modifier.padding(start = 4.dp))
        }
    }
}

@Composable
private fun DayNumber(cell: DayCell, size: Int) {
    val colors = TaskeniTheme.colors
    Box(
        Modifier
            .sizeIn(minWidth = size.dp, minHeight = size.dp)
            .clip(CircleShape)
            .background(if (cell.isSelected) colors.accent else androidx.compose.ui.graphics.Color.Transparent)
            .then(if (cell.isToday && !cell.isSelected) Modifier.border(2.dp, colors.highlight, CircleShape) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            "${cell.day}",
            style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
            fontWeight = if (cell.isToday || cell.isSelected) FontWeight.SemiBold else FontWeight.Normal,
            color = if (cell.isSelected) colors.onAccent else colors.ink,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
    }
}

@Composable
private fun DayHeader(title: String, canAdd: Boolean, onAdd: () -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    Row(modifier.padding(horizontal = Metrics.gutter).padding(top = 16.dp, bottom = 4.dp).padding(start = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = colors.ink, modifier = Modifier.weight(1f).semantics { heading() })
        TextButton(onClick = onAdd, enabled = canAdd, modifier = Modifier.semantics { contentDescription = "Add a task due $title" }) {
            LucideIcon("plus", null, size = 18.dp)
            Spacer(Modifier.width(6.dp))
            Text("Add")
        }
    }
}
