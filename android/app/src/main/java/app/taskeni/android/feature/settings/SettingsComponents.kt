package app.taskeni.android.feature.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.add
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.imePadding
import app.taskeni.android.feature.board.TipIconButton
import app.taskeni.android.feature.board.handCursor
import app.taskeni.android.feature.board.outsideCutout
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.ListItemShapes
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MediumFlexibleTopAppBar
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedListItem
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.Tone
import app.taskeni.android.designsystem.readable

/**
 * A Settings page: a medium flexible app bar with Back, then the page's groups in a readable column
 * (centred on tablets and desktop windows). Pull to refresh when [onRefresh] is given.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun SettingsPage(
    title: String,
    onBack: () -> Unit,
    refreshing: Boolean = false,
    onRefresh: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val scroll = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    // On wide windows the content is a centred readable column; the bar's title and Back line up with it.
    BoxWithConstraints(Modifier.fillMaxSize()) {
    val side = ((maxWidth - Metrics.readableWidth) / 2).coerceAtLeast(0.dp)
    Scaffold(
        modifier = Modifier.nestedScroll(scroll.nestedScrollConnection),
        containerColor = TaskeniTheme.colors.page,
        topBar = {
            MediumFlexibleTopAppBar(
                title = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                navigationIcon = { TipIconButton("Back", onClick = onBack) { LucideIcon("arrow-left", "Back") } },
                windowInsets = TopAppBarDefaults.windowInsets.add(WindowInsets(left = side, right = side)),
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = TaskeniTheme.colors.page,
                    scrolledContainerColor = MaterialTheme.colorScheme.surfaceContainer,
                ),
                scrollBehavior = scroll,
                modifier = Modifier.outsideCutout(),
            )
        },
    ) { padding ->
        val body: @Composable () -> Unit = {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                Column(
                    Modifier
                        .readable()
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = Metrics.gutter)
                        .padding(top = 8.dp, bottom = 32.dp),
                    verticalArrangement = Arrangement.spacedBy(24.dp),
                    content = content,
                )
            }
        }
        // Fields (profile, password, server) stay above the keyboard.
        val area = Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding).imePadding().outsideCutout()
        if (onRefresh != null) {
            PullToRefreshBox(isRefreshing = refreshing, onRefresh = onRefresh, modifier = area) { body() }
        } else {
            Box(area) { body() }
        }
    }
    }
}

/** One row of a [SettingsGroup]. */
internal sealed interface SettingsItem {
    val key: String
}

internal data class LinkItem(
    override val key: String,
    val title: String,
    val icon: String? = null,
    val tone: String = "gray",
    val value: String? = null,
    val valueColor: Color? = null,
    val supporting: String? = null,
    /** Opens outside the app (an arrow instead of a chevron). */
    val external: Boolean = false,
    val destructive: Boolean = false,
    val enabled: Boolean = true,
    val busy: Boolean = false,
    val checked: Boolean = false,
    /** No chevron (rows that act in place, like Version). */
    val plain: Boolean = false,
    /** Replaces the icon tile (workspace tiles, avatars). */
    val leading: (@Composable () -> Unit)? = null,
    val onLongClick: (() -> Unit)? = null,
    val onLongClickLabel: String? = null,
    val onClick: (() -> Unit)?,
) : SettingsItem

internal data class ToggleItem(
    override val key: String,
    val title: String,
    val detail: String? = null,
    val checked: Boolean,
    val enabled: Boolean = true,
    val onChange: (Boolean) -> Unit,
) : SettingsItem

internal data class CustomItem(override val key: String, val content: @Composable () -> Unit) : SettingsItem

/** A titled group of connected rows (Material 3 Expressive segmented list), with an optional footer. */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun SettingsGroup(title: String?, items: List<SettingsItem>, footer: String? = null, footerColor: Color? = null) {
    Column(Modifier.fillMaxWidth()) {
        if (title != null) {
            Text(
                title,
                style = MaterialTheme.typography.labelLarge,
                color = TaskeniTheme.colors.secondary,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp).semantics { heading() },
            )
        }
        Column(verticalArrangement = Arrangement.spacedBy(ListItemDefaults.SegmentedGap)) {
            items.forEachIndexed { index, item ->
                val shapes = ListItemDefaults.segmentedShapes(index, items.size)
                when (item) {
                    is LinkItem -> LinkRow(item, shapes)
                    is ToggleItem -> ToggleRow(item, shapes)
                    is CustomItem -> CustomRow(item, shapes)
                }
            }
        }
        if (footer != null) {
            Text(
                footer,
                style = MaterialTheme.typography.bodySmall,
                color = footerColor ?: TaskeniTheme.colors.secondary,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp),
            )
        }
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun rowColors() = ListItemDefaults.segmentedColors(
    containerColor = TaskeniTheme.colors.surface,
    // Switch rows don't change colour when on: the switch says it.
    selectedContainerColor = TaskeniTheme.colors.surface,
    disabledContainerColor = TaskeniTheme.colors.surface,
)

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun LinkRow(item: LinkItem, shapes: ListItemShapes) {
    val colors = TaskeniTheme.colors
    val ink = if (item.destructive) colors.danger else colors.ink
    val leading: (@Composable () -> Unit)? = item.leading ?: item.icon?.let { { SettingsTile(it, if (item.destructive) "red" else item.tone) } }
    // At large text sizes the value moves under the title, so the title keeps its width.
    val valueBelow = item.value != null && LocalConfiguration.current.fontScale > 1.3f
    val below = listOfNotNull(item.supporting, item.value.takeIf { valueBelow })
    val supporting: (@Composable () -> Unit)? = if (below.isEmpty()) null else {
        {
            Column {
                item.supporting?.let { Text(it, color = colors.secondary) }
                if (valueBelow) Text(item.value, color = item.valueColor ?: colors.secondary)
            }
        }
    }
    val trailing: @Composable () -> Unit = {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (item.value != null && !valueBelow) {
                Text(
                    item.value,
                    style = MaterialTheme.typography.bodyMedium,
                    color = item.valueColor ?: colors.secondary,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = 8.dp).widthIn(max = 200.dp),
                )
            }
            when {
                item.busy -> {
                    Spacer(Modifier.width(8.dp))
                    CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                }
                item.checked -> {
                    Spacer(Modifier.width(8.dp))
                    LucideIcon("check", "Current", tint = colors.accent, size = 20.dp)
                }
                item.external -> {
                    Spacer(Modifier.width(8.dp))
                    LucideIcon("arrow-up-right", "Opens in the browser", tint = colors.tertiary, size = 18.dp)
                }
                item.onClick != null && !item.destructive && !item.plain -> {
                    Spacer(Modifier.width(4.dp))
                    LucideIcon("chevron-right", null, tint = colors.tertiary, size = 18.dp)
                }
            }
        }
    }
    val onClick = item.onClick
    if (onClick == null) {
        SegmentedListItem(
            shapes = shapes,
            colors = rowColors(),
            leadingContent = leading,
            supportingContent = supporting,
            trailingContent = trailing,
            modifier = Modifier.semantics(mergeDescendants = true) {},
        ) { Text(item.title, color = ink) }
    } else {
        SegmentedListItem(
            onClick = onClick,
            shapes = shapes,
            enabled = item.enabled,
            colors = rowColors(),
            onLongClick = item.onLongClick,
            onLongClickLabel = item.onLongClickLabel,
            modifier = Modifier.handCursor(item.enabled),
            leadingContent = leading,
            supportingContent = supporting,
            trailingContent = trailing,
        ) { Text(item.title, color = ink) }
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun ToggleRow(item: ToggleItem, shapes: ListItemShapes) {
    SegmentedListItem(
        checked = item.checked,
        onCheckedChange = item.onChange,
        shapes = shapes.copy(selectedShape = shapes.shape),
        enabled = item.enabled,
        colors = rowColors(),
        supportingContent = item.detail?.let { { Text(it, color = TaskeniTheme.colors.secondary) } },
        trailingContent = { Switch(checked = item.checked, onCheckedChange = null, enabled = item.enabled) },
    ) {
        Text(item.title, color = TaskeniTheme.colors.ink)
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun CustomRow(item: CustomItem, shapes: ListItemShapes) {
    SegmentedListItem(shapes = shapes, colors = rowColors(), content = item.content)
}

/** A row's icon on its tone (the iOS Settings tiles). */
@Composable
internal fun SettingsTile(icon: String, tone: String, size: Dp = 36.dp) {
    val dark = TaskeniTheme.colors.dark
    val t = remember(tone, dark) { Tone.of(tone, dark) }
    Box(Modifier.size(size).clip(RoundedCornerShape(size * 0.3f)).background(t.fill), contentAlignment = Alignment.Center) {
        LucideIcon(icon, null, tint = t.ink, size = size * 0.55f)
    }
}

/** A short note on a page (under a group or alone). */
@Composable
internal fun SettingsNote(text: String, modifier: Modifier = Modifier) {
    Text(text, style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary, modifier = modifier.padding(horizontal = 16.dp))
}
