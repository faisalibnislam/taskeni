package app.taskeni.android.feature.home

import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyItemScope
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.PlainTooltip
import androidx.compose.material3.Text
import androidx.compose.material3.TooltipAnchorPosition
import androidx.compose.material3.TooltipBox
import androidx.compose.material3.TooltipDefaults
import androidx.compose.material3.rememberTooltipState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerHoverIcon
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import app.taskeni.android.shell.isWide

/*
 * Adaptive helpers shared by Home, My tasks, Inbox and Search (all phones, foldables, tablets and
 * desktop windows). The tooltip and cursor are local stand-ins for the design system's helpers;
 * swap them when those land.
 */

/**
 * A plain tooltip over one icon-only control: shows on mouse hover, long-press and keyboard focus.
 * [text] is normally the control's content description.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun Tooltipped(text: String, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    TooltipBox(
        positionProvider = TooltipDefaults.rememberTooltipPositionProvider(TooltipAnchorPosition.Above),
        tooltip = { PlainTooltip { Text(text) } },
        state = rememberTooltipState(),
        modifier = modifier,
        content = content,
    )
}

/** The hand cursor over something that opens or does something (mouse, trackpad, stylus hover). */
internal fun Modifier.handCursor(): Modifier = pointerHoverIcon(PointerIcon.Hand)

/**
 * Room under the last row of a tab root's list so it scrolls clear of the New task button: the
 * extended FAB (56dp), the Scaffold's 16dp spacing, the FAB's own 4dp and 16dp to breathe. Wide
 * windows put New task on the rail, so they only keep a short margin.
 */
internal val FabClearance = 92.dp

/** The list's bottom content padding: the Scaffold's inset (navigation bar, keyboard) plus [FabClearance] on phones. */
@Composable
internal fun listBottom(scaffold: PaddingValues): Dp = scaffold.calculateBottomPadding() + if (isWide()) 24.dp else FabClearance

/**
 * Applies the Scaffold's top and side insets (top bar, landscape cutouts) to a list's container and
 * consumes them; the bottom inset goes to the list's content padding instead so rows scroll behind
 * the navigation bar and the FAB.
 */
@Composable
internal fun Modifier.scaffoldSides(scaffold: PaddingValues): Modifier {
    val dir = LocalLayoutDirection.current
    return this
        .padding(top = scaffold.calculateTopPadding(), start = scaffold.calculateStartPadding(dir), end = scaffold.calculateEndPadding(dir))
        .consumeWindowInsets(scaffold)
}

/** A key press once (not on release, not while held). */
internal val KeyEvent.pressed: Boolean get() = type == KeyEventType.KeyDown && nativeKeyEvent.repeatCount == 0

/** Ctrl (⌘ on a Mac keyboard) held. */
internal val KeyEvent.command: Boolean get() = isCtrlPressed || isMetaPressed

/** Ctrl+R or F5 refreshes the page. */
internal fun Modifier.refreshShortcut(refresh: () -> Unit): Modifier = onPreviewKeyEvent { e ->
    if (e.pressed && ((e.command && e.key == Key.R) || e.key == Key.F5)) { refresh(); true } else false
}

/** Material 3 Expressive motion for rows entering, leaving and moving in lazy lists. */
@Immutable
internal class ItemMotion(val fade: FiniteAnimationSpec<Float>, val place: FiniteAnimationSpec<IntOffset>)

/** A lazy row or header that fades in and out and slides to its new place with [motion]. */
internal fun LazyItemScope.motionItem(motion: ItemMotion): Modifier =
    Modifier.animateItem(fadeInSpec = motion.fade, placementSpec = motion.place, fadeOutSpec = motion.fade)

/** Reads the motion scheme once per list (not per row). */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun rememberItemMotion(): ItemMotion {
    val scheme = MaterialTheme.motionScheme
    return remember(scheme) { ItemMotion(scheme.defaultEffectsSpec(), scheme.defaultSpatialSpec()) }
}
