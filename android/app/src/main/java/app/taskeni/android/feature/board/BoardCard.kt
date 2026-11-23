package app.taskeni.android.feature.board

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.AvatarStack
import app.taskeni.android.designsystem.DueBadge
import app.taskeni.android.designsystem.DueTone
import app.taskeni.android.designsystem.LabelChip
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.PriorityFlag
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.domain.DueStatus
import coil3.compose.AsyncImage

/** [DueStatus.Kind] as the badge's colour (a plain function, usable outside composition). */
internal fun DueStatus.Kind.badgeTone(): DueTone = when (this) {
    DueStatus.Kind.OVERDUE -> DueTone.Overdue
    DueStatus.Kind.TODAY -> DueTone.Today
    DueStatus.Kind.TOMORROW, DueStatus.Kind.SOON -> DueTone.Soon
    DueStatus.Kind.DONE -> DueTone.Done
    else -> DueTone.Later
}

internal val CardShape = RoundedCornerShape(16.dp)

/**
 * A task as a card in a board column: cover, labels, the name in Geist, then due date, priority,
 * checklist, subtasks, files and the people on it. Semantics are set by the caller (one element).
 */
@Composable
internal fun BoardCardBody(card: CardUi, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    Column(modifier.padding(12.dp).clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        card.coverUrl?.let { url ->
            AsyncImage(
                model = url,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxWidth().height(76.dp).clip(RoundedCornerShape(10.dp)).background(colors.raised),
            )
        }
        if (card.labels.isNotEmpty()) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp), itemVerticalAlignment = Alignment.CenterVertically) {
                card.labels.take(3).forEach { LabelChip(it) }
                if (card.labels.size > 3) Text("+${card.labels.size - 3}", style = MaterialTheme.typography.labelSmall, color = colors.secondary)
            }
        }
        Row(verticalAlignment = Alignment.Top) {
            if (card.done) {
                LucideIcon("circle-check", null, Modifier.padding(top = 3.dp), tint = colors.success, size = 16.dp)
                Spacer(Modifier.width(6.dp))
            }
            Text(
                card.title,
                style = TaskeniTheme.type.taskName,
                color = if (card.done) colors.tertiary else colors.ink,
                textDecoration = if (card.done) TextDecoration.LineThrough else null,
                maxLines = 5,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            // With nothing else to show, the people sit beside the name.
            if (!card.hasMeta && card.people.isNotEmpty()) {
                Spacer(Modifier.width(8.dp))
                AvatarStack(card.people, size = 22.dp)
            }
        }
        if (card.hasMeta) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                FlowRow(
                    Modifier.weight(1f),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                    itemVerticalAlignment = Alignment.CenterVertically,
                ) {
                    if (card.due.kind != DueStatus.Kind.NONE) DueBadge(card.due.text, card.due.kind.badgeTone())
                    PriorityFlag(card.priority)
                    if (card.checklistTotal > 0) Count("square-check", "${card.checklistDone}/${card.checklistTotal}", complete = card.checklistDone == card.checklistTotal)
                    if (card.subtasksTotal > 0) Count("list-checks", "${card.subtasksDone}/${card.subtasksTotal}", complete = card.subtasksDone == card.subtasksTotal)
                    if (card.files > 0) Count("paperclip", "${card.files}", complete = false)
                }
                if (card.people.isNotEmpty()) {
                    Spacer(Modifier.width(8.dp))
                    AvatarStack(card.people, size = 22.dp)
                }
            }
        }
    }
}

@Composable
private fun Count(icon: String, text: String, complete: Boolean) {
    val tint = if (complete) TaskeniTheme.colors.success else TaskeniTheme.colors.tertiary
    Row(verticalAlignment = Alignment.CenterVertically) {
        LucideIcon(icon, null, tint = tint, size = 13.dp)
        Spacer(Modifier.width(3.dp))
        Text(text, style = MaterialTheme.typography.labelMedium, color = tint, maxLines = 1)
    }
}

/** A thin rounded line, for drop indicators. */
@Composable
internal fun DropLine(modifier: Modifier = Modifier, color: Color = TaskeniTheme.colors.highlight, thickness: Dp = 3.dp) {
    Box(modifier.height(thickness).clip(RoundedCornerShape(thickness)).background(color))
}
