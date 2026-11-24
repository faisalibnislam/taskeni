package app.taskeni.shell.widget

import android.content.Context
import androidx.core.content.edit
import androidx.glance.appwidget.updateAll
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import app.taskeni.shell.DeviceStore
import app.taskeni.shell.ShortcutsPublisher
import app.taskeni.shell.TaskeniApi
import kotlinx.serialization.Serializable
import java.util.concurrent.TimeUnit

/** What the widgets show, cached on the device so they draw without a network call. */
@Serializable
data class WidgetSnapshot(
    val signedIn: Boolean = false,
    val workspace: String = "",
    val today: String = "",
    val overdue: Int = 0,
    val dueToday: Int = 0,
    val tasks: List<Row> = emptyList(),
    val unread: Int = 0,
    val updatedAt: Long = 0,
) {
    @Serializable
    data class Row(val id: String, val key: String, val title: String, val board: String, val boardId: String, val overdue: Boolean, val time: String?)
}

object WidgetData {
    private const val FILE = "widgets"
    private const val KEY = "snapshot"

    fun read(context: Context): WidgetSnapshot =
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE).getString(KEY, null)
            ?.let { runCatching { TaskeniApi.wire.decodeFromString(WidgetSnapshot.serializer(), it) }.getOrNull() }
            ?: WidgetSnapshot(signedIn = DeviceStore(context).link != null)

    fun write(context: Context, s: WidgetSnapshot) =
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit { putString(KEY, TaskeniApi.wire.encodeToString(WidgetSnapshot.serializer(), s)) }

    fun clear(context: Context) = context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit { clear() }

    /** Overdue first, then today's by time; at most [limit]. */
    fun snapshotFrom(home: TaskeniApi.Home, now: Long, limit: Int = 8): WidgetSnapshot {
        fun row(t: TaskeniApi.TaskSummary, overdue: Boolean) = WidgetSnapshot.Row(t.id, t.key, t.title, t.board, t.boardId, overdue, t.dueTime)
        val rows = home.overdue.filter { !it.done }.map { row(it, true) } +
            home.dueToday.filter { !it.done }.sortedBy { it.dueTime ?: "99:99" }.map { row(it, false) }
        return WidgetSnapshot(
            signedIn = true,
            workspace = home.workspace?.name.orEmpty(),
            today = home.today,
            overdue = home.counts.overdue,
            dueToday = home.counts.today,
            tasks = rows.take(limit),
            unread = home.unread,
            updatedAt = now,
        )
    }

    /** Redraws both widgets from what's stored (no network). */
    suspend fun redraw(context: Context) {
        TodayWidget().updateAll(context)
        TimerWidget().updateAll(context)
    }

    /** Fetch now (after a link, a share, the app coming back), then redraw. */
    fun refreshSoon(context: Context) {
        WorkManager.getInstance(context).enqueueUniqueWork(
            "widgets-now", ExistingWorkPolicy.REPLACE,
            OneTimeWorkRequestBuilder<WidgetRefreshWorker>()
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .build(),
        )
    }

    /** Every 30 minutes while signed in (the dates roll over, other people assign tasks). */
    fun schedulePeriodic(context: Context) {
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            "widgets-periodic", ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<WidgetRefreshWorker>(30, TimeUnit.MINUTES)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .build(),
        )
    }

    fun cancelAll(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork("widgets-periodic")
        WorkManager.getInstance(context).cancelUniqueWork("widgets-now")
    }
}

/** `GET /home` with the device token → the widgets' snapshot, the running timer and the app shortcuts. */
class WidgetRefreshWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val store = DeviceStore(applicationContext)
        val link = store.link ?: run {
            WidgetData.write(applicationContext, WidgetSnapshot(signedIn = false))
            WidgetData.redraw(applicationContext)
            return Result.success()
        }
        return try {
            val api = TaskeniApi(link)
            val home = api.home()
            WidgetData.write(applicationContext, WidgetData.snapshotFrom(home, System.currentTimeMillis()))
            // The page tells us about timers while it's open; this keeps the widget right when it isn't.
            store.timer = home.runningTimer?.let { DeviceStore.Timer(it.key, it.title, it.board, it.startedAt.toLong()) }
            store.badge = home.unread
            runCatching { ShortcutsPublisher.publishBoards(applicationContext, api.boards().boards) }
            WidgetData.redraw(applicationContext)
            Result.success()
        } catch (e: TaskeniApi.ApiError.SignedOut) {
            store.link = null
            WidgetData.write(applicationContext, WidgetSnapshot(signedIn = false))
            WidgetData.redraw(applicationContext)
            Result.success()
        } catch (e: Exception) {
            if (runAttemptCount < 3) Result.retry() else Result.failure()
        }
    }
}
