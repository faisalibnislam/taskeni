package app.taskeni.android.feature.board

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.Text
import androidx.compose.material3.TooltipAnchorPosition
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.rememberTooltipState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerHoverIcon

/*
 * Local stand-ins for the design system's tooltip and cursor helpers (the platform builder adds the
 * shared ones; swap these for them at merge). Used by Boards, a board, the task page, Quick add,
 * sign-in and Settings.
 */

/**
 * Keeps content out of a display cutout on the side (a notch in landscape). The Scaffolds' default
 * insets are the system bars only, which leave the cutout out. Consumes what it applies, so nested
 * screens don't pad twice.
 */
@Composable
internal fun Modifier.outsideCutout(): Modifier = windowInsetsPadding(WindowInsets.displayCutout.only(WindowInsetsSides.Horizontal))

/** The hand cursor over something you can click (mouse and trackpad); the default when disabled. */
internal fun Modifier.handCursor(enabled: Boolean = true): Modifier =
    if (enabled) pointerHoverIcon(PointerIcon.Hand) else this

/** The open-hand cursor over something you can pick up and drag. */
internal fun Modifier.grabCursor(): Modifier = pointerHoverIcon(PointerIcon(android.view.PointerIcon.TYPE_GRAB))

/** The closed-hand cursor while dragging (set on the drag surface, overriding its children). */
internal fun Modifier.grabbingCursor(active: Boolean): Modifier =
    if (active) pointerHoverIcon(PointerIcon(android.view.PointerIcon.TYPE_GRABBING), overrideDescendants = true) else this

/**
 * A plain tooltip on [content] (hover with a mouse, long-press on touch, keyboard focus). [text] is
 * normally the icon's content description, optionally with its shortcut: "New task (Ctrl+N)".
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun Tip(text: String, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    TooltipBox(
        positionProvider = TooltipDefaults.rememberTooltipPositionProvider(TooltipAnchorPosition.Above),
        tooltip = { PlainTooltip { Text(text) } },
        state = rememberTooltipState(),
        modifier = modifier,
    ) { content() }
}

/** An [IconButton] with a tooltip and the hand cursor: every icon-only button in these screens. */
@Composable
internal fun TipIconButton(
    tooltip: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable () -> Unit,
) {
    Tip(tooltip) {
        IconButton(onClick = onClick, enabled = enabled, modifier = modifier.handCursor(enabled)) { content() }
    }
}
