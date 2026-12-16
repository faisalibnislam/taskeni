package app.taskeni.shell.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.os.SystemClock
import android.widget.RemoteViews
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.AndroidRemoteViews
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.items
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.color.ColorProvider
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider as GlanceColor
import app.taskeni.shell.DeviceStore
import app.taskeni.shell.LaunchCommand
import app.taskeni.shell.R

/** Taskeni's own colours (dynamic colour is off, as in the apps): page, ink, muted, the yellow mark. */
private object W {
    val page: GlanceColor = ColorProvider(day = Color(0xFFFFFFFF), night = Color(0xFF1B1F1D))
    val ink: GlanceColor = ColorProvider(day = Color(0xFF1E2120), night = Color(0xFFEEF2EF))
    val muted: GlanceColor = ColorProvider(day = Color(0xFF4F5652), night = Color(0xFFBFC6C1))
    val danger: GlanceColor = ColorProvider(day = Color(0xFFB3261E), night = Color(0xFFF2B8B5))
    val chip: GlanceColor = ColorProvider(day = Color(0xFFF6E47D), night = Color(0xFFF6E47D))
    val onChip: GlanceColor = ColorProvider(day = Color(0xFF1E2120), night = Color(0xFF1E2120))
}

private fun open(context: Context, path: String): Action = actionStartActivity(LaunchCommand.navigateIntent(context, path))
private fun newTask(context: Context): Action = actionStartActivity(LaunchCommand.internalIntent(context, LaunchCommand.ACTION_NEW_TASK))

/** "Today": overdue and due-today tasks, tap one to open it, + for a new task. */
class TodayWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val snap = WidgetData.read(context)
        provideContent { TodayContent(context, snap) }
    }
}

@Composable
private fun TodayContent(context: Context, s: WidgetSnapshot) {
    Column(GlanceModifier.fillMaxSize().background(W.page).cornerRadius(20.dp).padding(14.dp)) {
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(GlanceModifier.defaultWeight().clickable(open(context, "/my"))) {
                Text("Today", style = TextStyle(color = W.ink, fontSize = 16.sp, fontWeight = FontWeight.Medium))
                val sub = when {
                    !s.signedIn -> "Open Taskeni to sign in"
                    s.overdue > 0 -> "${s.overdue} overdue · ${s.dueToday} due today"
                    else -> "${s.dueToday} due today"
                }
                Text(sub, style = TextStyle(color = if (s.signedIn && s.overdue > 0) W.danger else W.muted, fontSize = 12.sp), maxLines = 1)
            }
            Box(
                GlanceModifier.size(36.dp).background(W.chip).cornerRadius(18.dp).clickable(newTask(context))
                    .semantics { contentDescription = "New task" },
                contentAlignment = Alignment.Center,
            ) {
                Image(ImageProvider(R.drawable.lc_plus), contentDescription = null, colorFilter = ColorFilter.tint(W.onChip), modifier = GlanceModifier.size(18.dp))
            }
        }
        Spacer(GlanceModifier.height(8.dp))
        when {
            !s.signedIn -> Text("Sign in to the app once, then the widget shows your day.", style = TextStyle(color = W.muted, fontSize = 13.sp),
                modifier = GlanceModifier.clickable(open(context, "/")))
            s.tasks.isEmpty() -> Text("Nothing due today.", style = TextStyle(color = W.muted, fontSize = 13.sp))
            else -> LazyColumn {
                items(s.tasks, itemId = { it.id.hashCode().toLong() }) { row ->
                    Column(GlanceModifier.fillMaxWidth().padding(vertical = 6.dp).clickable(open(context, "/b/${row.boardId}/t/${row.id}"))) {
                        Text(row.title, style = TextStyle(color = W.ink, fontSize = 14.sp), maxLines = 1)
                        val meta = listOfNotNull(if (row.overdue) "Overdue" else row.time, row.board.ifBlank { null }).joinToString(" · ")
                        if (meta.isNotEmpty()) Text(meta, style = TextStyle(color = if (row.overdue) W.danger else W.muted, fontSize = 12.sp), maxLines = 1)
                    }
                }
            }
        }
    }
}

/** The running timer with a live clock and Stop; "No timer running" otherwise. */
class TimerWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode = SizeMode.Single

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val timer = DeviceStore(context).timer
        val signedIn = DeviceStore(context).link != null
        provideContent { TimerContent(context, timer, signedIn) }
    }
}

@Composable
private fun TimerContent(context: Context, t: DeviceStore.Timer?, signedIn: Boolean) {
    Column(GlanceModifier.fillMaxSize().background(W.page).cornerRadius(20.dp).padding(14.dp).clickable(open(context, "/my"))) {
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Image(ImageProvider(R.drawable.lc_timer), contentDescription = null, colorFilter = ColorFilter.tint(W.muted), modifier = GlanceModifier.size(16.dp))
            Spacer(GlanceModifier.width(6.dp))
            Text("Timer", style = TextStyle(color = W.muted, fontSize = 12.sp), modifier = GlanceModifier.defaultWeight())
            if (t != null) {
                Box(
                    GlanceModifier.background(W.chip).cornerRadius(14.dp).padding(horizontal = 12.dp, vertical = 5.dp)
                        .clickable(actionStartActivity(LaunchCommand.internalIntent(context, LaunchCommand.ACTION_STOP_TIMER).putExtra(LaunchCommand.EXTRA_TASK_KEY, t.taskKey)))
                        .semantics { contentDescription = "Stop the timer" },
                ) {
                    Text("Stop", style = TextStyle(color = W.onChip, fontSize = 13.sp, fontWeight = FontWeight.Medium))
                }
            }
        }
        Spacer(GlanceModifier.height(8.dp))
        if (t == null) {
            Text(if (signedIn) "No timer running" else "Open Taskeni to sign in", style = TextStyle(color = W.ink, fontSize = 14.sp))
        } else {
            Text(t.taskTitle.ifBlank { t.taskKey }, style = TextStyle(color = W.ink, fontSize = 14.sp), maxLines = 2)
            if (t.boardName.isNotBlank()) Text(t.boardName, style = TextStyle(color = W.muted, fontSize = 12.sp), maxLines = 1)
            Spacer(GlanceModifier.height(6.dp))
            // A live clock: a RemoteViews Chronometer counts on its own, with no updates from the app.
            val chrono = RemoteViews(context.packageName, R.layout.widget_chronometer).apply {
                setChronometer(R.id.chronometer, SystemClock.elapsedRealtime() - (System.currentTimeMillis() - t.startedAt), null, true)
            }
            AndroidRemoteViews(chrono)
        }
    }
}

class TodayWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TodayWidget()
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        WidgetData.refreshSoon(context)
    }
}

class TimerWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TimerWidget()
}
