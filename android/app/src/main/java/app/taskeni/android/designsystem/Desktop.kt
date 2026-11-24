package app.taskeni.android.designsystem

import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonColors
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.Text
import androidx.compose.material3.TooltipAnchorPosition
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.rememberTooltipState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerHoverIcon
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/*
 * Desktop and big-screen input helpers (Chromebooks, desktop windows, tablets with a keyboard and
 * mouse): tooltips on icon-only controls and pointer cursors. Every screen should use these instead of
 * a bare IconButton so hover, long-press and keyboard focus all explain what an icon does.
 */

/**
 * Wraps one control in a Material plain tooltip that shows on hover, long-press and keyboard focus.
 * [text] is short, sentence case and normally the control's content description; add a shortcut hint
 * only when it's real ("New task (Ctrl+N)"). The tooltip never replaces the control's own label.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WithTooltip(text: String, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    TooltipBox(
        positionProvider = TooltipDefaults.rememberTooltipPositionProvider(TooltipAnchorPosition.Below),
        tooltip = { PlainTooltip { Text(text) } },
        state = rememberTooltipState(),
        modifier = modifier,
        content = content,
    )
}

/**
 * The icon-only button every screen should use: a Lucide icon whose [label] is both its TalkBack label
 * and its tooltip, a hand cursor while enabled, and an optional [shortcut] hint in the tooltip only.
 */
@Composable
fun TooltipIconButton(
    icon: String,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    shortcut: String? = null,
    tint: Color = Color.Unspecified,
    iconSize: Dp = 24.dp,
    colors: IconButtonColors = IconButtonDefaults.iconButtonColors(),
) {
    WithTooltip(if (shortcut != null) "$label ($shortcut)" else label) {
        IconButton(onClick = onClick, modifier = modifier.handCursor(enabled), enabled = enabled, colors = colors) {
            if (tint == Color.Unspecified) LucideIcon(icon, label, size = iconSize) else LucideIcon(icon, label, tint = tint, size = iconSize)
        }
    }
}

/** The back arrow of a pushed page's top bar, with its tooltip. */
@Composable
fun BackIconButton(onClick: () -> Unit, modifier: Modifier = Modifier, label: String = "Back") =
    TooltipIconButton("arrow-left", label, onClick, modifier)

// ---- Pointer cursors ----

private val GrabIcon = PointerIcon(android.view.PointerIcon.TYPE_GRAB)
private val GrabbingIcon = PointerIcon(android.view.PointerIcon.TYPE_GRABBING)
private val ColumnResizeIcon = PointerIcon(android.view.PointerIcon.TYPE_HORIZONTAL_DOUBLE_ARROW)
private val WaitIcon = PointerIcon(android.view.PointerIcon.TYPE_WAIT)

/** Hand cursor for links and icon-only controls while they're active (the default cursor otherwise). */
fun Modifier.handCursor(enabled: Boolean = true): Modifier =
    if (enabled) pointerHoverIcon(PointerIcon.Hand) else this

/**
 * Grab cursor for something the person can pick up and move (board cards, reorderable rows);
 * grabbing while [dragging].
 */
fun Modifier.dragCursor(dragging: Boolean): Modifier =
    pointerHoverIcon(if (dragging) GrabbingIcon else GrabIcon, overrideDescendants = dragging)

/** Left-right resize cursor for vertical splitters (the list-detail pane handle). */
fun Modifier.columnResizeCursor(): Modifier = pointerHoverIcon(ColumnResizeIcon, overrideDescendants = true)

/** Wait cursor over a region that is briefly busy (submitting, a local import). */
fun Modifier.busyCursor(busy: Boolean): Modifier =
    if (busy) pointerHoverIcon(WaitIcon, overrideDescendants = true) else this
