package app.taskeni.android.feature.inbox

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberSwipeToDismissBoxState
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.Avatar
import app.taskeni.android.designsystem.AvatarStack
import app.taskeni.android.designsystem.BoardTile
import app.taskeni.android.designsystem.DueBadge
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.tone
import app.taskeni.android.feature.home.Tooltipped
import app.taskeni.android.feature.home.handCursor
import java.time.Instant
import java.time.ZoneId

/** What a card asks the screen for besides the view model's actions. */
class InboxCardCallbacks(
    val open: (InboxCardModel) -> Unit,
    val pickReminder: (InboxCardModel) -> Unit,
)

/**
 * One Inbox card: the task (board tile, title in Geist, key · board · list, due, people), its newest
 * updates with comment bubbles and likes, and the reminder. Swipe right to toggle read, left to
 * archive; long-press, right-click or the ⋮ button for every action; TalkBack gets them all as
 * custom actions on the card's heading.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun InboxCard(card: InboxCardModel, actions: InboxActions, callbacks: InboxCardCallbacks, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    var menu by rememberSaveable { mutableStateOf(false) }
    val swipe = rememberSwipeToDismissBoxState()

    LaunchedEffect(swipe.currentValue) {
        when (swipe.currentValue) {
            SwipeToDismissBoxValue.StartToEnd -> { actions.toggleRead(card); swipe.snapTo(SwipeToDismissBoxValue.Settled) }
            SwipeToDismissBoxValue.EndToStart -> { actions.archive(card); swipe.snapTo(SwipeToDismissBoxValue.Settled) }
            else -> Unit
        }
    }

    val readLabel = if (card.unread) "Mark as read" else "Mark as unread"
    val archiveLabel = if (card.archived) "Move to Inbox" else "Archive"
    val bookmarkLabel = if (card.bookmarked) "Remove bookmark" else "Bookmark"
    val a11y = remember(card, actions, callbacks) {
        buildList {
            add(CustomAccessibilityAction("Open") { callbacks.open(card); true })
            add(CustomAccessibilityAction(readLabel) { actions.toggleRead(card); true })
            add(CustomAccessibilityAction(archiveLabel) { actions.archive(card); true })
            add(CustomAccessibilityAction(bookmarkLabel) { actions.bookmark(card); true })
            if (card.mine && !card.done && card.taskId != null) add(CustomAccessibilityAction("Mark done") { actions.markDone(card); true })
            if (card.taskId != null) {
                add(CustomAccessibilityAction("Remind me tomorrow morning") { remindQuick(card, actions, "tomorrow"); true })
                add(CustomAccessibilityAction("Remind me next Monday") { remindQuick(card, actions, "monday"); true })
                add(CustomAccessibilityAction("Remind me at a chosen time") { callbacks.pickReminder(card); true })
                if (card.reminderId != null) add(CustomAccessibilityAction("Cancel reminder") { actions.cancelReminder(card); true })
            }
        }
    }

    SwipeToDismissBox(
        state = swipe,
        modifier = modifier.clip(RoundedCornerShape(Metrics.cardRadius)),
        backgroundContent = {
            val toRead = swipe.dismissDirection == SwipeToDismissBoxValue.StartToEnd
            val toArchive = swipe.dismissDirection == SwipeToDismissBoxValue.EndToStart
            val bg = when {
                toRead -> colors.swipeInfo
                toArchive -> colors.swipeDone
                else -> Color.Transparent
            }
            Box(
                Modifier.fillMaxSize().background(bg).padding(horizontal = 24.dp),
                contentAlignment = if (toArchive) Alignment.CenterEnd else Alignment.CenterStart,
            ) {
                if (toRead || toArchive) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        val icon = if (toRead) (if (card.unread) "eye" else "mail") else (if (card.archived) "archive-restore" else "archive")
                        val label = if (toRead) (if (card.unread) "Read" else "Unread") else (if (card.archived) "Inbox" else "Archive")
                        LucideIcon(icon, null, tint = Color.White, size = 20.dp)
                        Spacer(Modifier.width(8.dp))
                        Text(label, color = Color.White, style = MaterialTheme.typography.labelLarge)
                    }
                }
            }
        },
    ) {
        Surface(color = colors.surface, shape = RoundedCornerShape(Metrics.cardRadius), modifier = Modifier.fillMaxWidth()) {
            Column(Modifier.padding(bottom = 8.dp)) {
                // Head: the task. Opens it; long-press / right-click for the menu.
                Row(
                    Modifier
                        .fillMaxWidth()
                        .pointerInput(Unit) {
                            awaitPointerEventScope {
                                while (true) {
                                    val e = awaitPointerEvent()
                                    if (e.type == PointerEventType.Press && e.buttons.isSecondaryPressed) menu = true
                                }
                            }
                        }
                        .handCursor()
                        .combinedClickable(onClick = { callbacks.open(card) }, onLongClick = { menu = true }, onLongClickLabel = "Actions")
                        .semantics(mergeDescendants = true) {
                            customActions = a11y
                            stateDescription = listOfNotNull(if (card.unread) "Unread" else null, if (card.bookmarked) "Bookmarked" else null).joinToString(", ")
                        }
                        .padding(start = 16.dp, top = 12.dp, bottom = 4.dp),
                    verticalAlignment = Alignment.Top,
                ) {
                    if (card.boardId != null) {
                        BoardTile(card.boardIcon, card.boardColorHex, card.boardId, Modifier.padding(top = 2.dp), size = 32.dp)
                        Spacer(Modifier.width(12.dp))
                    }
                    Column(Modifier.weight(1f).padding(top = 2.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            card.title,
                            style = if (card.unread) TaskeniTheme.type.taskNameEmphasized else TaskeniTheme.type.taskName,
                            color = if (card.done) colors.tertiary else colors.ink,
                            textDecoration = if (card.done) TextDecoration.LineThrough else null,
                            maxLines = 3,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (card.meta != null) {
                            Text(card.meta, style = MaterialTheme.typography.labelMedium, color = colors.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                        if (card.done || card.due != null || card.assignees.isNotEmpty()) {
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                                verticalArrangement = Arrangement.spacedBy(4.dp),
                                itemVerticalAlignment = Alignment.CenterVertically,
                            ) {
                                if (card.done) DoneTag()
                                else card.due?.let { d -> DueBadge(d.text, d.kind.tone(), Modifier.semantics { contentDescription = d.spoken }) }
                                if (card.assignees.isNotEmpty()) AvatarStack(card.assignees, size = 22.dp)
                            }
                        }
                    }
                    if (card.bookmarked) {
                        LucideIcon("bookmark", null, Modifier.padding(start = 8.dp, top = 4.dp), tint = colors.accent, size = 16.dp)
                    }
                    if (card.unread) {
                        Box(Modifier.padding(start = 8.dp, top = 9.dp).size(9.dp).clip(CircleShape).background(colors.unread))
                    }
                    Box {
                        Tooltipped("More actions") {
                            IconButton(onClick = { menu = true }, modifier = Modifier.handCursor()) {
                                LucideIcon("ellipsis-vertical", "More for ${card.title}", tint = colors.secondary, size = 20.dp)
                            }
                        }
                        InboxCardMenu(card, menu, onDismiss = { menu = false }, actions = actions, callbacks = callbacks)
                    }
                }

                Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    card.updates.forEach { u -> InboxUpdateRow(u, onOpen = { callbacks.open(card) }, onLike = { actions.like(u) }) }
                    if (card.hiddenUpdates > 0 || card.canCollapse) {
                        TextButton(onClick = { actions.toggleExpanded(card) }, modifier = Modifier.heightIn(min = Metrics.touch)) {
                            Text(
                                when {
                                    card.canCollapse -> "Show fewer"
                                    card.hiddenUpdates == 1 -> "Show 1 earlier update"
                                    else -> "Show ${card.hiddenUpdates} earlier updates"
                                },
                            )
                        }
                    }
                    if (card.reminderText != null) {
                        ReminderPill(card.reminderText, onCancel = { actions.cancelReminder(card) })
                    }
                }
            }
        }
    }
}

private fun remindQuick(card: InboxCardModel, actions: InboxActions, id: String) {
    InboxModel.quickReminders(Instant.now(), ZoneId.systemDefault()).firstOrNull { it.id == id }?.let { actions.remind(card, it.atMillis) }
}

@Composable
private fun DoneTag() {
    val colors = TaskeniTheme.colors
    Text(
        "Done",
        Modifier.clip(RoundedCornerShape(6.dp)).background(colors.successFill).padding(horizontal = 6.dp, vertical = 2.dp),
        style = MaterialTheme.typography.labelMedium,
        color = colors.success,
    )
}

/** An update: who did what and when, the unread weight, and the comment with its like. */
@Composable
private fun InboxUpdateRow(u: InboxUpdateModel, onOpen: () -> Unit, onLike: () -> Unit) {
    val colors = TaskeniTheme.colors
    Row(verticalAlignment = Alignment.Top) {
        if (u.actor != null) {
            Avatar(u.actor, Modifier.padding(top = 2.dp), size = 28.dp)
        } else {
            Box(Modifier.padding(top = 2.dp).size(28.dp).clip(CircleShape).background(colors.raised), contentAlignment = Alignment.Center) {
                LucideIcon(u.icon, null, tint = colors.secondary, size = 16.dp)
            }
        }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            FlowRow(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 32.dp)
                    .handCursor()
                    .clickable(onClick = onOpen)
                    .semantics(mergeDescendants = true) { if (!u.read) stateDescription = "Unread" },
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    u.line,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = if (u.read) FontWeight.Normal else FontWeight.SemiBold,
                    color = colors.ink,
                )
                Text(u.time, style = MaterialTheme.typography.labelMedium, color = colors.secondary)
            }
            val c = u.comment
            if (c != null) {
                Column(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(Metrics.rowRadius)).background(colors.raised).padding(start = 12.dp, end = 4.dp, top = 10.dp),
                ) {
                    Text(c.body, style = MaterialTheme.typography.bodyMedium, color = colors.ink, maxLines = 4, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(end = 8.dp))
                    LikeButton(c.liked, c.likes, onLike)
                }
            }
        }
    }
}

@Composable
private fun LikeButton(liked: Boolean, likes: Int, onLike: () -> Unit) {
    val colors = TaskeniTheme.colors
    val tint = if (liked) colors.accent else colors.secondary
    Row(
        Modifier
            .heightIn(min = Metrics.touch)
            .widthIn(min = Metrics.touch)
            .clip(RoundedCornerShape(12.dp))
            .handCursor()
            .clickable(onClick = onLike, role = Role.Button)
            .clearAndSetSemantics {
                role = Role.Button
                contentDescription = if (liked) "Unlike" else "Like"
                stateDescription = if (likes == 1) "1 like" else "$likes likes"
            }
            .padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LucideIcon("thumbs-up", null, tint = tint, size = 16.dp)
        Spacer(Modifier.width(6.dp))
        Text(
            if (likes > 0) "$likes" else "Like",
            style = MaterialTheme.typography.labelLarge,
            fontWeight = if (liked) FontWeight.SemiBold else FontWeight.Normal,
            color = tint,
        )
    }
}

/** "Reminder Tue, Nov 24, 3:00 PM" with a button that cancels it. */
@Composable
private fun ReminderPill(text: String, onCancel: () -> Unit) {
    val colors = TaskeniTheme.colors
    Row(
        Modifier.clip(RoundedCornerShape(50)).background(colors.infoFill).padding(start = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LucideIcon("alarm-clock", null, tint = colors.info, size = 15.dp)
        Spacer(Modifier.width(6.dp))
        Text(text, style = MaterialTheme.typography.labelLarge, color = colors.info, modifier = Modifier.weight(1f, fill = false))
        Tooltipped("Cancel reminder") {
            IconButton(onClick = onCancel, modifier = Modifier.handCursor()) { LucideIcon("x", "Cancel reminder", tint = colors.info, size = 16.dp) }
        }
    }
}

/** The card's menu (long-press, right-click, ⋮). "Remind me" opens its times in the same menu. */
@Composable
fun InboxCardMenu(card: InboxCardModel, expanded: Boolean, onDismiss: () -> Unit, actions: InboxActions, callbacks: InboxCardCallbacks) {
    val colors = TaskeniTheme.colors
    var reminders by rememberSaveable { mutableStateOf(false) }
    val dismiss = { reminders = false; onDismiss() }
    DropdownMenu(expanded = expanded, onDismissRequest = dismiss) {
        @Composable
        fun item(label: String, icon: String, destructive: Boolean = false, run: () -> Unit) = DropdownMenuItem(
            text = { Text(label, color = if (destructive) colors.danger else colors.ink) },
            leadingIcon = { LucideIcon(icon, null, tint = if (destructive) colors.danger else colors.secondary, size = 20.dp) },
            onClick = { dismiss(); run() },
        )
        if (reminders) {
            val quick = remember { InboxModel.quickReminders(Instant.now(), ZoneId.systemDefault()) }
            quick.forEach { q -> item("${q.label}, ${q.time}", "alarm-clock") { actions.remind(card, q.atMillis) } }
            item("Pick a date and time…", "calendar") { callbacks.pickReminder(card) }
            if (card.reminderId != null) {
                HorizontalDivider()
                item("Cancel reminder", "x", destructive = true) { actions.cancelReminder(card) }
            }
        } else {
            item("Open", "arrow-up-right") { callbacks.open(card) }
            if (card.mine && !card.done && card.taskId != null) item("Mark done", "circle-check") { actions.markDone(card) }
            HorizontalDivider()
            item(if (card.unread) "Mark as read" else "Mark as unread", if (card.unread) "eye" else "mail") { actions.toggleRead(card) }
            item(if (card.bookmarked) "Remove bookmark" else "Bookmark", "bookmark") { actions.bookmark(card) }
            if (card.taskId != null) {
                DropdownMenuItem(
                    text = { Text(if (card.reminderId == null) "Remind me" else "Change reminder", color = colors.ink) },
                    leadingIcon = { LucideIcon("alarm-clock", null, tint = colors.secondary, size = 20.dp) },
                    trailingIcon = { LucideIcon("chevron-right", null, tint = colors.secondary, size = 18.dp) },
                    onClick = { reminders = true },
                )
            }
            item(if (card.archived) "Move to Inbox" else "Archive", if (card.archived) "archive-restore" else "archive") { actions.archive(card) }
        }
    }
}
