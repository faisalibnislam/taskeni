package app.taskeni.android.shell

import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.IconButton
import androidx.compose.material3.LargeFlexibleTopAppBar
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.TopAppBarScrollBehavior
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.window.core.layout.WindowSizeClass
import app.taskeni.android.designsystem.Avatar
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.TooltipIconButton
import app.taskeni.android.designsystem.WithTooltip
import app.taskeni.android.designsystem.handCursor
import app.taskeni.android.model.Person

/** Who is signed in, where: for the account button and greetings. Provided by the shell. */
@Immutable
data class AccountInfo(val me: Person?, val workspaceName: String?, val demo: Boolean = false)

val LocalAccount = staticCompositionLocalOf { AccountInfo(null, null) }

/** Whether the window is at least medium width (tablet, foldable open, desktop window). */
@Composable
fun isWide(): Boolean = currentWindowAdaptiveInfo().windowSizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND)

/**
 * The top bar of every tab's first page: a large flexible title that collapses on scroll, then
 * New task (when there's no FAB) and the account button (opens Settings).
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun RootTopBar(
    title: String,
    scrollBehavior: TopAppBarScrollBehavior,
    subtitle: String? = null,
    showAddAction: Boolean = false,
    actions: @Composable RowScope.() -> Unit = {},
) {
    val nav = LocalNavigator.current
    val account = LocalAccount.current
    LargeFlexibleTopAppBar(
        title = { Text(title, style = TaskeniTheme.type.bigTitle, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        subtitle = subtitle?.let { { Text(it, style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary) } },
        actions = {
            actions()
            if (showAddAction) {
                TooltipIconButton("plus", "New task", onClick = { nav.quickAdd() }, shortcut = "Ctrl+N")
            }
            WithTooltip("Account and settings (Ctrl+,)") {
                IconButton(
                    onClick = { nav.openSettings() },
                    modifier = Modifier.handCursor().semantics { contentDescription = "Account and settings" },
                ) {
                    val me = account.me
                    if (me != null) Avatar(me, Modifier.clearAndSetSemantics {}, size = 30.dp) else LucideIcon("user", null)
                }
            }
        },
        colors = TopAppBarDefaults.topAppBarColors(
            containerColor = TaskeniTheme.colors.page,
            scrolledContainerColor = MaterialTheme.colorScheme.surfaceContainer,
        ),
        scrollBehavior = scrollBehavior,
    )
}

/** The expressive "New task" button for phones (on wide windows the top bar carries it instead). */
@Composable
fun NewTaskFab(boardId: String? = null, listId: String? = null, expanded: Boolean = true, modifier: Modifier = Modifier) {
    if (isWide()) return
    val nav = LocalNavigator.current
    // Tells the shell a FAB is on screen, so snackbars rise above it.
    val tracker = LocalFabTracker.current
    if (tracker != null) {
        DisposableEffect(tracker) {
            tracker.count++
            onDispose { tracker.count-- }
        }
    }
    // The tooltip adds the shortcut (and the label while the button is collapsed to its icon).
    WithTooltip("New task (Ctrl+N)") {
        ExtendedFloatingActionButton(
            onClick = { nav.quickAdd(boardId, listId) },
            expanded = expanded,
            // Collapsed (scrolled), the button is icon-only: the icon carries the label then.
            icon = { LucideIcon("plus", if (expanded) null else "New task") },
            text = { Text("New task") },
            modifier = modifier.padding(bottom = 4.dp).handCursor(),
            containerColor = MaterialTheme.colorScheme.primary,
            contentColor = MaterialTheme.colorScheme.onPrimary,
        )
    }
}

/** How many New task FABs are on screen (the shell lifts snackbars above them). */
@Stable
class FabTracker {
    var count by mutableIntStateOf(0)
}

val LocalFabTracker = staticCompositionLocalOf<FabTracker?> { null }
