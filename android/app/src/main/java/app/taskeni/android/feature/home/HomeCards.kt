package app.taskeni.android.feature.home

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularWavyProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.WavyProgressIndicatorDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.taskeni.android.designsystem.Avatar
import app.taskeni.android.designsystem.AvatarStack
import app.taskeni.android.designsystem.BoardTile
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.Metrics
import app.taskeni.android.designsystem.TaskRow
import app.taskeni.android.designsystem.TaskeniTheme

/*
 * Home's cards (iOS Features/Home): At a glance, Your tasks, Inbox, My week ahead, Waiting on me,
 * Done lately, My time this week, My boards, Following and Workspace. Each takes ready-made state
 * and callbacks; none reads a view model.
 */

// ---- At a glance ----

private val GaugeSize = 168.dp
private val GaugeStroke = 5.dp
/** About eight waves around the ring: a gentle swell, not a squiggle. */
private val GaugeWavelength = 64.dp
/** The wave drifts slowly (the default moves a whole wavelength a second). */
private val GaugeWaveSpeed = 10.dp

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun GlanceCard(n: GlanceNumbers, onOpenMyTasks: () -> Unit, onOpenSet: (TaskSetSource) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    val progress by animateFloatAsState(n.fraction, WavyProgressIndicatorDefaults.ProgressAnimationSpec, label = "glance")
    val density = LocalDensity.current
    val stroke = remember(density) { with(density) { Stroke(width = GaugeStroke.toPx(), cap = StrokeCap.Round) } }
    HomeCard(modifier) {
        CardHeader("At a glance")
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .handCursor()
                .clickable(onClickLabel = "Open My tasks", role = Role.Button, onClick = onOpenMyTasks)
                .padding(vertical = 8.dp)
                .clearAndSetSemantics {
                    contentDescription = "Assigned to you"
                    stateDescription = "${n.done} of ${n.total} done, ${n.open} open"
                    role = Role.Button
                    onClick("Open My tasks") { onOpenMyTasks(); true }
                },
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(contentAlignment = Alignment.Center) {
                // A refined ring: a thin stroke and a long, slow wave. The defaults are made for 48dp
                // spinners and turn lumpy and loud at this size. (Material 3 1.5 draws amplitudes
                // between 0 and 1 flat, so the wave is calmed by its length and stroke instead.)
                CircularWavyProgressIndicator(
                    progress = { progress },
                    modifier = Modifier.size(GaugeSize),
                    color = MaterialTheme.colorScheme.primary,
                    trackColor = colors.track,
                    stroke = stroke,
                    trackStroke = stroke,
                    gapSize = 6.dp,
                    wavelength = GaugeWavelength,
                    waveSpeed = GaugeWaveSpeed,
                )
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(GaugeSize - 44.dp)) {
                    Text(
                        "${n.percent}%",
                        style = TaskeniTheme.type.bigNumber,
                        color = colors.ink,
                        maxLines = 1,
                        autoSize = androidx.compose.foundation.text.TextAutoSize.StepBased(minFontSize = 6.sp, maxFontSize = TaskeniTheme.type.bigNumber.fontSize),
                    )
                    Text(
                        "${n.done} of ${n.total} done",
                        style = MaterialTheme.typography.bodySmall,
                        color = colors.secondary,
                        maxLines = 1,
                        textAlign = TextAlign.Center,
                        autoSize = androidx.compose.foundation.text.TextAutoSize.StepBased(minFontSize = 6.sp, maxFontSize = MaterialTheme.typography.bodySmall.fontSize),
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                IconText("circle-check", "${n.done} done")
                IconText("circle", "${n.open} open")
            }
        }
        val wells = @Composable { m: Modifier ->
            GlanceWell("Overdue", n.overdue, "triangle-alert", if (n.overdue > 0) colors.danger else colors.secondary, m) { onOpenSet(TaskSetSource.Overdue) }
            GlanceWell("Due in 7 days", n.soon, "calendar-days", colors.secondary, m) { onOpenSet(TaskSetSource.Soon) }
        }
        if (largeText()) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { wells(Modifier.fillMaxWidth()) }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { wells(Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun IconText(icon: String, text: String) {
    val colors = TaskeniTheme.colors
    Row(verticalAlignment = Alignment.CenterVertically) {
        LucideIcon(icon, null, tint = colors.secondary, size = 16.dp)
        Spacer(Modifier.width(6.dp))
        Text(text, style = MaterialTheme.typography.bodyMedium, color = colors.secondary)
    }
}

@Composable
private fun GlanceWell(title: String, count: Int, icon: String, tint: androidx.compose.ui.graphics.Color, modifier: Modifier, onClick: () -> Unit) {
    val colors = TaskeniTheme.colors
    Column(
        modifier
            .clip(RoundedCornerShape(16.dp))
            .background(colors.raised)
            .handCursor()
            .clickable(onClickLabel = "Show these tasks", role = Role.Button, onClick = onClick)
            .heightIn(min = Metrics.touch)
            .padding(12.dp)
            .semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            LucideIcon(icon, null, tint = tint, size = 16.dp)
            Spacer(Modifier.width(6.dp))
            Text(title, style = MaterialTheme.typography.labelLarge, color = tint)
        }
        Text(HomeFormat.count(count, "task"), style = MaterialTheme.typography.titleLarge.copy(fontFeatureSettings = "tnum"), fontWeight = FontWeight.SemiBold, color = colors.ink)
    }
}

// ---- Your tasks ----

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun YourTasksCard(
    lists: Map<YourTasksTab, List<WorkTask>>,
    today: String,
    commands: TaskCommands,
    onAskPriority: (WorkTask) -> Unit,
    onSeeAll: () -> Unit,
    modifier: Modifier = Modifier,
    initialTab: YourTasksTab = YourTasksTab.All,
) {
    var tab by rememberSaveable { mutableStateOf(initialTab) }
    val shown = 5
    HomeCard(modifier, padding = PaddingValues(vertical = 16.dp)) {
        CardHeader("Your tasks", Modifier.padding(horizontal = 16.dp)) {
            TextButton(onClick = onSeeAll) { Text("See all") }
        }
        SegmentToggle(YourTasksTab.entries.map { it.label }, tab.ordinal, { tab = YourTasksTab.entries[it] }, Modifier.padding(horizontal = 16.dp))
        val motion = MaterialTheme.motionScheme
        // Switching tabs cross-fades the rows while the card eases to its new height.
        AnimatedContent(
            targetState = tab,
            transitionSpec = {
                (fadeIn(motion.defaultEffectsSpec()) togetherWith fadeOut(motion.fastEffectsSpec()))
                    .using(SizeTransform(clip = false) { _, _ -> motion.defaultSpatialSpec() })
            },
            label = "yourTasks",
        ) { shownTab ->
            val rows = lists[shownTab].orEmpty()
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (rows.isEmpty()) {
                    Box(Modifier.padding(horizontal = 16.dp)) { CardEmpty(shownTab.emptyMessage ?: "", title = shownTab.emptyTitle) }
                } else {
                    DividedRows(rows.take(shown), key = { it.id }) { t ->
                        val actions = remember(t, today, commands) { taskMenu(t, today, commands, onAskPriority) }
                        TaskRow(
                            t.row, today,
                            onClick = { commands.open(t) },
                            onToggleDone = { commands.setDone(t, it) },
                            onTomorrow = { commands.reschedule(t, app.taskeni.android.domain.DueText.add(1, today)) },
                            actions = actions,
                            modifier = Modifier.handCursor(),
                        )
                    }
                    if (rows.size > shown) {
                        TextButton(onClick = onSeeAll, modifier = Modifier.padding(horizontal = 4.dp)) { Text("See ${rows.size - shown} more") }
                    }
                }
            }
        }
    }
}

// ---- Inbox ----

@Composable
internal fun InboxCard(digest: InboxDigest, onOpen: (InboxGroup) -> Unit, onOpenInbox: () -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    HomeCard(modifier) {
        CardHeader("Inbox") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (digest.unread > 0) Tag("${digest.unread} unread", colors.danger, colors.dangerFill)
                TextButton(onClick = onOpenInbox) { Text("Open Inbox") }
            }
        }
        when {
            !digest.loaded -> SkeletonLines(3)
            digest.count == 0 -> Row(Modifier.heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
                LucideIcon("circle-check", null, tint = colors.success, size = 20.dp)
                Spacer(Modifier.width(10.dp))
                Text("You're all caught up", style = MaterialTheme.typography.titleSmall, color = colors.ink)
            }
            else -> {
                DividedRows(digest.top, key = { it.id }) { g ->
                    LinkRow(onClick = { onOpen(g) }, modifier = Modifier.semantics { if (g.unread) stateDescription = "Unread" }) {
                        if (g.actor != null) Avatar(g.actor, size = 30.dp) else Box(Modifier.size(30.dp).clip(CircleShape).background(colors.raised), contentAlignment = Alignment.Center) {
                            LucideIcon("bell", null, tint = colors.secondary, size = 16.dp)
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(g.title, style = TaskeniTheme.type.taskNameSmall, color = colors.ink, maxLines = 2)
                            Text(g.line, style = MaterialTheme.typography.bodySmall, color = colors.secondary, maxLines = 2)
                        }
                        if (g.unread) Box(Modifier.size(8.dp).clip(CircleShape).background(colors.unread))
                    }
                }
                if (digest.count > digest.top.size) {
                    TextButton(onClick = onOpenInbox) { Text("${digest.count - digest.top.size} more in your Inbox") }
                }
            }
        }
    }
}

// ---- My week ahead ----

@Composable
internal fun WeekCard(mine: MineUi, onOpenSet: (TaskSetSource) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    HomeCard(modifier) {
        CardHeader("My week ahead", note = "Next 7 days", trailing = if (mine.overdue > 0) {
            {
                TextButton(onClick = { onOpenSet(TaskSetSource.MineOverdue) }) {
                    LucideIcon("triangle-alert", null, tint = colors.danger, size = 16.dp)
                    Spacer(Modifier.width(6.dp))
                    Text("${mine.overdue} overdue", color = colors.danger)
                }
            }
        } else null)
        Row(Modifier.fillMaxWidth().heightIn(min = 160.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            mine.week.forEach { d ->
                DayColumn(
                    value = if (d.count == 0) "" else "${d.count}",
                    fraction = d.count.toFloat() / mine.weekPeak,
                    barMax = 100.dp,
                    color = when {
                        d.today -> colors.accent
                        d.weekend -> colors.track
                        else -> colors.data[1]
                    },
                    label = d.label,
                    emphasised = d.today,
                    spoken = "${d.title}: ${d.count}",
                    sublabel = d.dayOfMonth,
                    onClick = if (d.count > 0) ({ onOpenSet(TaskSetSource.Day(d.iso, d.title)) }) else null,
                )
            }
        }
    }
}

// ---- Waiting on me ----

@Composable
internal fun WaitingCard(mine: MineUi, onOpenTask: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    var picked by rememberSaveable { mutableIntStateOf(-1) }
    val tab = if (picked >= 0) picked else if (mine.blocking.isNotEmpty() || mine.review.isEmpty()) 0 else 1
    HomeCard(modifier) {
        CardHeader("Waiting on me", info = "Work others can't start until yours is done, and tasks waiting for your sign-off.")
        SegmentToggle(listOf("Holding up ${mine.blocking.size}", "To sign off ${mine.review.size}"), tab, { picked = it })
        val rows = if (tab == 0) mine.blocking else mine.review
        if (rows.isEmpty()) {
            CardEmpty(if (tab == 0) "None of your tasks is holding anyone up." else "Nothing you asked for is waiting in review.")
        } else {
            DividedRows(rows, key = { it.id }) { r ->
                LinkRow(onClick = { onOpenTask(r.ref) }) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(r.title, style = TaskeniTheme.type.taskNameSmall, color = colors.ink)
                        Text(r.detail, style = MaterialTheme.typography.bodySmall, color = if (r.danger) colors.danger else colors.secondary)
                    }
                    if (r.people.isNotEmpty()) AvatarStack(r.people, size = 22.dp)
                }
            }
        }
    }
}

// ---- Done lately ----

@Composable
internal fun DoneCard(done: DoneUi, onOpenTask: (String) -> Unit, onOpenSet: (TaskSetSource) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    HomeCard(modifier) {
        CardHeader("Done lately", note = done.note, info = "“Usual” is your middle week of the 7 before.")
        Row(verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
                Text("${done.count}", style = TaskeniTheme.type.bigNumber, color = colors.ink)
                Text(if (done.count == 1) "task this week" else "tasks this week", style = MaterialTheme.typography.bodyMedium, color = colors.secondary)
            }
            MiniBars(
                done.weeks,
                Modifier.semantics {
                    contentDescription = "Done per week"
                    stateDescription = done.weeks.joinToString(", ")
                },
            )
        }
        if (done.rows.isEmpty()) {
            CardEmpty("Nothing finished in the last 7 days yet.")
        } else {
            DividedRows(done.rows, key = { it.id }) { r ->
                LinkRow(onClick = { onOpenTask(r.ref) }) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(r.title, style = TaskeniTheme.type.taskNameSmall, color = colors.ink)
                        Text(r.detail, style = MaterialTheme.typography.bodySmall, color = colors.secondary)
                    }
                }
            }
            if (done.total > done.rows.size) {
                TextButton(onClick = { onOpenSet(TaskSetSource.DoneLately) }) { Text("Show all ${done.total}") }
            }
        }
    }
}

// ---- My time this week ----

@Composable
internal fun TimeCard(time: TimeUi, onOpenBoard: (String, String) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    HomeCard(modifier) {
        CardHeader("My time this week", note = time.note)
        Row(Modifier.fillMaxWidth().heightIn(min = 120.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            time.days.forEach { d ->
                DayColumn(
                    value = d.value,
                    fraction = d.minutes.toFloat() / time.peak,
                    barMax = 70.dp,
                    color = if (d.today) colors.accent else colors.data[2],
                    label = d.label,
                    emphasised = d.today,
                    spoken = d.spoken,
                )
            }
        }
        if (time.boards.isNotEmpty()) {
            DividedRows(time.boards, key = { it.id }) { b ->
                LinkRow(onClick = { onOpenBoard(b.id, b.name) }) {
                    BoardTile(b.icon, b.colorHex, b.id, size = 28.dp)
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row {
                            Text(b.name, style = MaterialTheme.typography.bodyMedium, color = colors.ink, modifier = Modifier.weight(1f), maxLines = 1)
                            Text(b.label, style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"), color = colors.secondary)
                        }
                        LinearProgressIndicator(
                            progress = { b.share },
                            modifier = Modifier.fillMaxWidth().height(6.dp),
                            color = MaterialTheme.colorScheme.primary,
                            trackColor = colors.track,
                            drawStopIndicator = {},
                        )
                    }
                }
            }
        }
        val footer = if (time.estN > 0) buildAnnotatedString {
            append("On the ${HomeFormat.count(time.estN, "task")} you finished in 30 days with an estimate, you logged ")
            withStyle(SpanStyle(color = if (time.over) colors.warning else colors.ink, fontWeight = FontWeight.SemiBold)) { append(time.logged) }
            append(" against ${time.estimated} estimated (${time.percent}%).")
        } else buildAnnotatedString { append("Estimate a task and log time on it to compare the two here.") }
        Text(footer, style = MaterialTheme.typography.bodySmall, color = colors.secondary)
    }
}

// ---- My boards ----

@Composable
internal fun BoardsCard(boards: List<BoardUi>, onOpenBoard: (String, String) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    HomeCard(modifier) {
        CardHeader("My boards")
        if (boards.isEmpty()) {
            CardEmpty("You aren't on any boards yet.", icon = "columns-3")
        } else {
            DividedRows(boards, key = { it.id }) { b ->
                val (ink, fill) = when (b.health) {
                    HomeFormat.Health.Risk -> colors.danger to colors.dangerFill
                    HomeFormat.Health.Attention -> colors.warning to colors.warningFill
                    HomeFormat.Health.Good -> colors.success to colors.successFill
                }
                LinkRow(onClick = { onOpenBoard(b.id, b.name) }) {
                    BoardTile(b.icon, b.colorHex, b.id, size = 32.dp)
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        androidx.compose.foundation.layout.FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                            itemVerticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(b.name, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium, color = colors.ink)
                            Tag(b.health.label, ink, fill)
                        }
                        Text(b.detail, style = MaterialTheme.typography.bodySmall, color = if (b.overdue) colors.danger else colors.secondary)
                    }
                }
            }
        }
    }
}

// ---- Following ----

@Composable
internal fun FollowingCard(items: List<FollowUi>, onOpenTask: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    var limit by rememberSaveable { mutableIntStateOf(5) }
    HomeCard(modifier) {
        CardHeader("Following", note = "Last 14 days", info = "Tasks you follow but aren't assigned to.")
        if (items.isEmpty()) {
            CardEmpty("Nothing new on the tasks you follow.", icon = "eye")
        } else {
            DividedRows(items.take(limit), key = { it.id }) { x ->
                LinkRow(onClick = x.ref?.let { r -> { onOpenTask(r) } }) {
                    x.who?.let { Avatar(it, size = 30.dp) }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(x.line, style = MaterialTheme.typography.bodyMedium, color = colors.ink)
                        Text(x.detail, style = MaterialTheme.typography.bodySmall, color = colors.secondary, maxLines = 2)
                    }
                }
            }
            if (items.size > limit) TextButton(onClick = { limit += 12 }) { Text("Show more") }
        }
    }
}

// ---- Workspace ----

private data class WorkspacePage(val title: String, val icon: String)

private val workspacePages = listOf(
    WorkspacePage("Team", "users"), WorkspacePage("Reports", "chart-column"),
    WorkspacePage("Activity", "activity"), WorkspacePage("Analytics", "gauge"),
)

/** Team, Reports, Activity and Analytics: shown, not yet built on Android. */
@Composable
internal fun WorkspaceCard(modifier: Modifier = Modifier) {
    val colors = TaskeniTheme.colors
    HomeCard(modifier) {
        CardHeader("Workspace")
        DividedRows(workspacePages, key = { it.title }) { p ->
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = Metrics.touch)
                    .padding(vertical = 8.dp)
                    .semantics(mergeDescendants = true) {
                        disabled()
                        stateDescription = "Coming soon"
                    },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                LucideIcon(p.icon, null, tint = colors.tertiary, size = 20.dp)
                Text(p.title, style = MaterialTheme.typography.bodyLarge, color = colors.ink, modifier = Modifier.weight(1f).alpha(0.7f))
                Tag("Coming soon", colors.secondary, colors.raised)
            }
        }
    }
}

// ---- Loading ----

@Composable
internal fun SkeletonLines(n: Int) {
    val fill = TaskeniTheme.colors.raised
    Column(verticalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.padding(vertical = 6.dp)) {
        repeat(n) { i ->
            Box(Modifier.fillMaxWidth(if (i % 2 == 0) 0.85f else 0.6f).height(14.dp).clip(RoundedCornerShape(7.dp)).background(fill))
        }
    }
}

/** A card's shape while its data loads. */
@Composable
internal fun LoadingCard(modifier: Modifier = Modifier) {
    HomeCard(modifier.semantics { contentDescription = "Loading" }) {
        Box(Modifier.width(140.dp).height(18.dp).clip(RoundedCornerShape(9.dp)).background(TaskeniTheme.colors.raised))
        SkeletonLines(3)
    }
}
