package app.taskeni.android.designsystem

import android.graphics.BitmapFactory
import android.util.Base64
import android.util.LruCache
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.graphicsLayer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.selection.toggleable
import app.taskeni.android.R
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.Person

// ---- Icons ----

/** A Lucide icon by its web name ("calendar", "message-square"). Unknown names draw a circle. */
@Composable
fun LucideIcon(
    name: String,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    tint: Color = androidx.compose.material3.LocalContentColor.current,
    size: Dp = 24.dp,
) {
    Icon(
        painter = painterResource(LucideNames[name] ?: R.drawable.lc_circle),
        contentDescription = contentDescription,
        modifier = modifier.size(size),
        tint = tint,
    )
}

/** Whether the set carries [name]. */
fun hasLucide(name: String?): Boolean = name != null && LucideNames.containsKey(name)

// ---- People ----

private object AvatarCache {
    val images = LruCache<String, ImageBitmap>(64)
}

/** Decodes a data URL; base64 and bitmap decoding are slow, so call it off the main thread. */
private fun decodeDataUrl(url: String): ImageBitmap? {
    AvatarCache.images.get(url)?.let { return it }
    val comma = url.indexOf(',')
    if (!url.startsWith("data:") || comma < 0) return null
    return runCatching {
        val bytes = Base64.decode(url.substring(comma + 1), Base64.DEFAULT)
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
    }.getOrNull()?.also { AvatarCache.images.put(url, it) }
}

fun initials(name: String): String {
    val parts = name.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
    return when {
        parts.isEmpty() -> "?"
        parts.size == 1 -> parts[0].take(2).uppercase()
        else -> (parts.first().take(1) + parts.last().take(1)).uppercase()
    }
}

/** A person's photo (a data URL from the server) or their initials on their tone. */
@Composable
fun Avatar(person: Person, modifier: Modifier = Modifier, size: Dp = 28.dp, ring: Color? = null) {
    val colors = TaskeniTheme.colors
    // A cached photo shows at once; a new one decodes off the main thread (initials meanwhile).
    val avatar = person.avatar
    val image by produceState(avatar?.let { AvatarCache.images.get(it) }, avatar) {
        value = avatar?.let { AvatarCache.images.get(it) }
        if (avatar != null && value == null) value = withContext(Dispatchers.Default) { decodeDataUrl(avatar) }
    }
    val tone = remember(person.color, person.id, colors.dark) {
        if (person.color != null) Tone.of(person.color, colors.dark) else Tone.hashed(person.id, colors.dark)
    }
    Box(
        modifier
            .size(size)
            .then(if (ring != null) Modifier.border(2.dp, ring, CircleShape) else Modifier)
            .clip(CircleShape)
            .background(tone.fill)
            .semantics { contentDescription = person.name },
        contentAlignment = Alignment.Center,
    ) {
        val photo = image
        if (photo != null) {
            Image(photo, null, Modifier.size(size), contentScale = ContentScale.Crop)
        } else {
            // Sized from the circle, not the font scale: at 200% text both the size and the inherited
            // line height would outgrow the circle and the initials would be clipped away.
            val glyph = with(LocalDensity.current) { (size * 0.38f).toSp() }
            Text(
                initials(person.name),
                color = tone.ink,
                style = TextStyle(
                    fontSize = glyph,
                    lineHeight = glyph,
                    fontWeight = FontWeight.SemiBold,
                    lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.Both),
                ),
                maxLines = 1,
                softWrap = false,
                modifier = Modifier.wrapContentSize(unbounded = true),
            )
        }
    }
}

/** Up to [max] overlapping avatars, then "+n". */
@Composable
fun AvatarStack(people: List<Person>, modifier: Modifier = Modifier, size: Dp = 24.dp, max: Int = 3) {
    val ring = TaskeniTheme.colors.surface
    Row(modifier.semantics(mergeDescendants = true) { contentDescription = people.joinToString { it.name } }) {
        people.take(max).forEachIndexed { i, p ->
            Avatar(p, Modifier.offset(x = (-6 * i).dp), size = size, ring = ring)
        }
        if (people.size > max) {
            Text("+${people.size - max}", style = MaterialTheme.typography.labelSmall, color = TaskeniTheme.colors.secondary,
                modifier = Modifier.align(Alignment.CenterVertically).offset(x = (-6 * max + 4).dp))
        }
    }
}

// ---- Boards ----

/** A board's pastel tile with its icon in fixed dark ink. */
@Composable
fun BoardTile(icon: String?, colorHex: String?, id: String, modifier: Modifier = Modifier, size: Dp = 32.dp) {
    val color = remember(colorHex, id) { BoardStyle.color(colorHex, id) }
    Box(
        modifier.size(size).clip(RoundedCornerShape(size * 0.3f)).background(color),
        contentAlignment = Alignment.Center,
    ) {
        LucideIcon(if (hasLucide(icon)) icon!! else "columns-3", null, tint = TaskeniTheme.colors.inkFixed, size = size * 0.55f)
    }
}

// ---- Task parts ----

/**
 * The round completion check. Toggling plays a spring and a confirm haptic; the outline takes the
 * priority colour, as on the web.
 */
@Composable
fun CompletionCheck(
    done: Boolean,
    onToggle: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    priority: String? = null,
    taskTitle: String = "",
    enabled: Boolean = true,
) {
    val colors = TaskeniTheme.colors
    val haptics = LocalHapticFeedback.current
    val ring = if (priority != null && priority != "none") colors.priority(priority).dot else colors.tertiary
    val fill by animateColorAsState(if (done) colors.success else Color.Transparent, MaterialTheme.motionScheme.fastEffectsSpec(), label = "fill")
    val scale by animateFloatAsState(if (done) 1f else 0.6f, MaterialTheme.motionScheme.fastSpatialSpec(), label = "check")
    Box(
        modifier
            .size(Metrics.touch)
            .toggleable(
                value = done,
                enabled = enabled,
                role = Role.Checkbox,
                onValueChange = {
                    haptics.performHapticFeedback(if (it) HapticFeedbackType.Confirm else HapticFeedbackType.ToggleOff)
                    onToggle(it)
                },
            )
            .handCursor(enabled)
            .semantics {
                contentDescription = if (taskTitle.isEmpty()) "Done" else "Done: $taskTitle"
                stateDescription = if (done) "Done" else "Not done"
            },
        contentAlignment = Alignment.Center,
    ) {
        // The animated fill and scale are read in the draw phase only, so a toggle animates without
        // recomposing the row on every frame.
        Box(
            Modifier
                .size(22.dp)
                .drawBehind { drawCircle(fill) }
                .border(if (done) 0.dp else 1.75.dp, if (done) Color.Transparent else ring, CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (done) LucideIcon("check", null, Modifier.graphicsLayer { scaleX = scale; scaleY = scale }, tint = Color.White, size = 14.dp)
        }
    }
}

@Composable
fun PriorityFlag(priority: String?, modifier: Modifier = Modifier, showLabel: Boolean = false) {
    if (priority == null || priority == "none") return
    val look = TaskeniTheme.colors.priority(priority)
    Row(modifier.semantics(mergeDescendants = true) { contentDescription = "${look.label} priority" }, verticalAlignment = Alignment.CenterVertically) {
        LucideIcon("flag", null, tint = look.dot, size = 14.dp)
        if (showLabel) {
            Spacer(Modifier.width(4.dp))
            Text(look.label, style = MaterialTheme.typography.labelMedium, color = look.ink)
        }
    }
}

@Composable
fun LabelChip(tag: LabelTag, modifier: Modifier = Modifier) {
    val tone = Tone.of(tag.tone, TaskeniTheme.colors.dark)
    Text(
        tag.name,
        modifier
            .clip(RoundedCornerShape(6.dp))
            .background(tone.fill)
            .padding(horizontal = 6.dp, vertical = 2.dp),
        style = MaterialTheme.typography.labelSmall,
        color = tone.ink,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** How urgent a due date is, for colour. */
enum class DueTone { Overdue, Today, Soon, Later, Done }

/** A due date as a small coloured label ("Today 3pm", "Overdue 2d", "Fri"). */
@Composable
fun DueBadge(text: String, tone: DueTone, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val (fg, icon) = when (tone) {
        DueTone.Overdue -> colors.danger to "calendar"
        DueTone.Today -> colors.ink to "calendar"
        DueTone.Soon -> colors.secondary to "calendar"
        DueTone.Later -> colors.tertiary to "calendar"
        DueTone.Done -> colors.tertiary to "calendar"
    }
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        if (tone == DueTone.Today) {
            Box(Modifier.size(6.dp).clip(CircleShape).background(colors.highlight))
            Spacer(Modifier.width(4.dp))
        } else {
            LucideIcon(icon, null, tint = fg, size = 13.dp)
            Spacer(Modifier.width(3.dp))
        }
        Text(text, style = MaterialTheme.typography.labelMedium, color = fg, maxLines = 1,
            fontWeight = if (tone == DueTone.Overdue || tone == DueTone.Today) FontWeight.Medium else FontWeight.Normal)
    }
}

// ---- Surfaces ----

/** A section title above a group of rows or a card. */
@Composable
fun SectionHeader(title: String, modifier: Modifier = Modifier, trailing: (@Composable () -> Unit)? = null) {
    Row(
        modifier.fillMaxWidth().heightIn(min = 40.dp).padding(horizontal = Metrics.gutter),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            title,
            style = MaterialTheme.typography.titleSmall,
            color = TaskeniTheme.colors.secondary,
            modifier = Modifier.weight(1f).semantics { heading() },
        )
        trailing?.invoke()
    }
}

/** A card on the page (surface colour, large radius, no elevation). */
@Composable
fun TaskeniCard(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(Metrics.cardRadius),
        color = TaskeniTheme.colors.surface,
        content = content,
    )
}

@Composable
fun EmptyState(icon: String, title: String, message: String? = null, modifier: Modifier = Modifier, action: (@Composable () -> Unit)? = null) {
    Column(
        modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(Modifier.size(56.dp).clip(CircleShape).background(TaskeniTheme.colors.raised), contentAlignment = Alignment.Center) {
            LucideIcon(icon, null, tint = TaskeniTheme.colors.secondary, size = 26.dp)
        }
        Spacer(Modifier.height(4.dp))
        Text(title, style = MaterialTheme.typography.titleMedium, color = TaskeniTheme.colors.ink, textAlign = TextAlign.Center)
        if (message != null) Text(message, style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary, textAlign = TextAlign.Center)
        if (action != null) { Spacer(Modifier.height(8.dp)); action() }
    }
}

/**
 * "You're offline" strip shown above content when there's no connection. Its colour runs under the
 * status bar; the text stays below it (and clear of a landscape camera cutout).
 */
@Composable
fun OfflineNotice(modifier: Modifier = Modifier, pending: Int = 0) {
    val colors = TaskeniTheme.colors
    Row(
        modifier
            .fillMaxWidth()
            .background(colors.warningFill)
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
            .padding(horizontal = Metrics.gutter, vertical = 8.dp)
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LucideIcon("cloud-off", null, tint = colors.warning, size = 16.dp)
        Spacer(Modifier.width(8.dp))
        Text(
            if (pending > 0) "Offline. $pending change${if (pending == 1) "" else "s"} will sync when you're back." else "Offline. Showing what was saved on this device.",
            style = MaterialTheme.typography.labelLarge, color = colors.warning,
        )
    }
}

/** Constrains content to a readable width and centres it (tablets, desktop windows). */
fun Modifier.readable(): Modifier = this.widthIn(max = Metrics.readableWidth)

@Immutable
data class Gap(val value: PaddingValues)
