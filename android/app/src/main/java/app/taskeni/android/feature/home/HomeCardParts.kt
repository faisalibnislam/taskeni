package app.taskeni.android.feature.home

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.ButtonGroupDefaults
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ToggleButton
import androidx.compose.material3.ToggleButtonDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskeniCard
import app.taskeni.android.designsystem.TaskeniTheme

/*
 * Home's card chrome: the card, its header (with an optional "About" note), rows that open
 * something, small tags, bar charts and the connected toggle used for a card's tabs.
 */

/** Whether text is set large enough (about 150% and up) that side-by-side pieces should stack. */
@Composable
internal fun largeText(): Boolean = LocalDensity.current.fontScale >= 1.5f

/** A Home card: the surface with 16dp padding and 12dp between its parts. */
@Composable
internal fun HomeCard(
    modifier: Modifier = Modifier,
    padding: PaddingValues = PaddingValues(16.dp),
    content: @Composable ColumnScope.() -> Unit,
) {
    TaskeniCard(modifier.fillMaxWidth()) {
        Column(Modifier.padding(padding), verticalArrangement = Arrangement.spacedBy(12.dp), content = content)
    }
}

/**
 * A card's title, an optional note under it, an "About" button that shows [info] inline, and a
 * trailing control. At large text the control moves under the title.
 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun CardHeader(
    title: String,
    modifier: Modifier = Modifier,
    note: String? = null,
    info: String? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    var showsInfo by rememberSaveable(title) { mutableStateOf(false) }
    val colors = TaskeniTheme.colors
    val titleBlock = @Composable {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    title,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = colors.ink,
                    modifier = Modifier.weight(1f, fill = false).semantics { heading() },
                )
                if (info != null) {
                    val label = if (showsInfo) "Hide about $title" else "About $title"
                    Tooltipped(label) {
                        IconButton(onClick = { showsInfo = !showsInfo }, modifier = Modifier.size(40.dp).handCursor()) {
                            LucideIcon("info", label, tint = colors.secondary, size = 18.dp)
                        }
                    }
                }
            }
            if (note != null) Text(note, style = MaterialTheme.typography.bodyMedium, color = colors.secondary)
        }
    }
    Column(modifier.fillMaxWidth()) {
        if (trailing == null) {
            titleBlock()
        } else if (largeText()) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { titleBlock(); trailing() }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { titleBlock() }
                Spacer(Modifier.width(8.dp))
                trailing()
            }
        }
        if (info != null) {
            val motion = MaterialTheme.motionScheme
            AnimatedVisibility(
                showsInfo,
                enter = expandVertically(motion.defaultSpatialSpec()) + fadeIn(motion.defaultEffectsSpec()),
                exit = shrinkVertically(motion.fastSpatialSpec()) + fadeOut(motion.fastEffectsSpec()),
            ) {
                Text(
                    info,
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.ink,
                    modifier = Modifier
                        .padding(top = 8.dp)
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(colors.raised)
                        .padding(12.dp),
                )
            }
        }
    }
}

/** A row inside a card that opens something: content, then a chevron. At least 48dp tall. */
@Composable
internal fun LinkRow(
    onClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    onClickLabel: String? = null,
    content: @Composable RowScope.() -> Unit,
) {
    Row(
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .then(if (onClick != null) Modifier.handCursor().clickable(onClickLabel = onClickLabel, role = Role.Button, onClick = onClick) else Modifier)
            .heightIn(min = Metrics.touch)
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        content()
        if (onClick != null) LucideIcon("chevron-right", null, tint = TaskeniTheme.colors.tertiary, size = 16.dp)
    }
}

/** Rows separated by hairlines. */
@Composable
internal fun <T> DividedRows(items: List<T>, key: (T) -> Any, row: @Composable (T) -> Unit) {
    Column {
        items.forEachIndexed { i, item ->
            androidx.compose.runtime.key(key(item)) {
                if (i > 0) HorizontalDivider(color = TaskeniTheme.colors.separator)
                row(item)
            }
        }
    }
}

/** A small status capsule ("At risk", "3 unread"). */
@Composable
internal fun Tag(text: String, ink: Color, fill: Color, modifier: Modifier = Modifier) {
    Text(
        text,
        modifier
            .clip(CircleShape)
            .background(fill)
            .padding(horizontal = 10.dp, vertical = 3.dp),
        style = MaterialTheme.typography.labelMedium,
        fontWeight = FontWeight.SemiBold,
        color = ink,
        maxLines = 1,
    )
}

/** A short message in a card that has nothing to show. */
@Composable
internal fun CardEmpty(text: String, icon: String = "circle-check", title: String? = null) {
    val colors = TaskeniTheme.colors
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        LucideIcon(icon, null, tint = colors.tertiary, size = 18.dp)
        Spacer(Modifier.width(10.dp))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            if (title != null) Text(title, style = MaterialTheme.typography.titleSmall, color = colors.ink)
            Text(text, style = MaterialTheme.typography.bodyMedium, color = colors.secondary)
        }
    }
}

/** Small bars, the last in ink (this week), the rest in a data colour. */
@Composable
internal fun MiniBars(values: List<Int>, modifier: Modifier = Modifier, height: Dp = 52.dp) {
    val colors = TaskeniTheme.colors
    val peak = (values.maxOrNull() ?: 1).coerceAtLeast(1)
    Row(modifier.height(height), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        values.forEachIndexed { i, v ->
            Box(
                Modifier
                    .width(9.dp)
                    .height((height * (v.toFloat() / peak)).coerceAtLeast(3.dp))
                    .clip(RoundedCornerShape(3.dp))
                    .background(if (i == values.lastIndex) colors.accent else colors.data[1]),
            )
        }
    }
}

/**
 * One column of a week chart: the value above, the bar, and the day under it. The day's name
 * shrinks to fit rather than clip at large text.
 */
@Composable
internal fun RowScope.DayColumn(
    value: String,
    fraction: Float,
    barMax: Dp,
    color: Color,
    label: String,
    emphasised: Boolean,
    spoken: String,
    sublabel: String? = null,
    onClick: (() -> Unit)? = null,
) {
    val colors = TaskeniTheme.colors
    Column(
        Modifier
            .weight(1f)
            .clip(RoundedCornerShape(12.dp))
            .then(if (onClick != null) Modifier.handCursor().clickable(role = Role.Button, onClick = onClick) else Modifier)
            .heightIn(min = Metrics.touch)
            .padding(vertical = 4.dp)
            .semantics(mergeDescendants = true) { contentDescription = spoken },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.Bottom),
    ) {
        Text(
            value.ifEmpty { " " },
            style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = "tnum"),
            color = colors.ink,
            maxLines = 1,
            autoSize = TextAutoSize.StepBased(minFontSize = 8.sp, maxFontSize = MaterialTheme.typography.labelMedium.fontSize),
        )
        Box(
            Modifier
                .fillMaxWidth(0.62f)
                .widthIn(max = 28.dp)
                .height((barMax * fraction).coerceAtLeast(if (fraction > 0f) 8.dp else 3.dp))
                .clip(RoundedCornerShape(6.dp))
                .background(color),
        )
        Text(
            label,
            style = MaterialTheme.typography.labelSmall,
            fontWeight = if (emphasised) FontWeight.SemiBold else FontWeight.Normal,
            color = if (emphasised) colors.ink else colors.secondary,
            maxLines = 1,
            textAlign = TextAlign.Center,
            autoSize = TextAutoSize.StepBased(minFontSize = 7.sp, maxFontSize = MaterialTheme.typography.labelSmall.fontSize),
        )
        if (sublabel != null) {
            Text(sublabel, style = MaterialTheme.typography.labelSmall, color = colors.secondary, maxLines = 1, overflow = TextOverflow.Clip)
        }
    }
}

/**
 * A card's tabs as a connected button group (Material 3 Expressive). Scrolls sideways rather than
 * squeezing labels at large text.
 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun SegmentToggle(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier, fill: Boolean = true) {
    val scroll = rememberScrollState()
    val large = largeText()
    Row(
        modifier
            .fillMaxWidth()
            .then(if (large || !fill) Modifier.horizontalScroll(scroll) else Modifier),
        horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween),
    ) {
        options.forEachIndexed { i, label ->
            ToggleButton(
                checked = i == selected,
                onCheckedChange = { onSelect(i) },
                modifier = (if (fill && !large) Modifier.weight(1f) else Modifier).semantics { role = Role.Tab },
                shapes = when (i) {
                    0 -> ButtonGroupDefaults.connectedLeadingButtonShapes()
                    options.lastIndex -> ButtonGroupDefaults.connectedTrailingButtonShapes()
                    else -> ButtonGroupDefaults.connectedMiddleButtonShapes()
                },
                colors = ToggleButtonDefaults.colors(
                    containerColor = TaskeniTheme.colors.raised,
                    contentColor = TaskeniTheme.colors.ink,
                ),
                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 8.dp),
            ) {
                Text(label, maxLines = 1, overflow = if (large || !fill) TextOverflow.Clip else TextOverflow.Ellipsis, style = MaterialTheme.typography.labelLarge)
            }
        }
    }
}
