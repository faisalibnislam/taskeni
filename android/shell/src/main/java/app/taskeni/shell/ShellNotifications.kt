package app.taskeni.shell

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * The shell's notifications:
 * - **Timer** (ongoing, silent): the running timer with a live clock and Stop, the Android
 *   counterpart of the iPhone Live Activity. From the bridge's `timer` messages.
 * - **Unread** (silent, minimum importance): "3 unread notifications", posted only while the app is
 *   in the background, so launchers that show badges show the count (the bridge's `badge`).
 * - **Activity**: push notifications from FCM, once the server sends them.
 */
object ShellNotifications {
    const val CH_TIMER = "timer"
    const val CH_UNREAD = "unread"
    const val CH_ACTIVITY = "activity"
    private const val ID_TIMER = 1
    private const val ID_UNREAD = 2

    fun createChannels(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannels(listOf(
            NotificationChannel(CH_TIMER, "Timer", NotificationManager.IMPORTANCE_LOW).apply {
                description = "The task timer while it runs"; setShowBadge(false)
            },
            NotificationChannel(CH_UNREAD, "Unread count", NotificationManager.IMPORTANCE_MIN).apply {
                description = "How many notifications are unread, for the app icon badge"; setShowBadge(true)
            },
            NotificationChannel(CH_ACTIVITY, "Activity", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Mentions, assignments, comments and reminders"
            },
        ))
    }

    fun canPost(context: Context): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun showTimer(context: Context, t: DeviceStore.Timer) {
        if (!canPost(context)) return
        val open = pending(context, 10, LaunchCommand.navigateIntent(context, "/my"))
        val stop = pending(context, 11, LaunchCommand.internalIntent(context, LaunchCommand.ACTION_STOP_TIMER).putExtra(LaunchCommand.EXTRA_TASK_KEY, t.taskKey))
        val n = NotificationCompat.Builder(context, CH_TIMER)
            .setSmallIcon(R.drawable.lc_timer)
            .setContentTitle(t.taskTitle.ifBlank { t.taskKey })
            .setContentText(listOf(t.taskKey, t.boardName).filter { it.isNotBlank() }.joinToString(" · "))
            .setWhen(t.startedAt)
            .setUsesChronometer(true)
            .setShowWhen(true)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_STOPWATCH)
            .setContentIntent(open)
            .addAction(R.drawable.lc_square, "Stop", stop)
            .setRequestPromotedOngoing(true)
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(ID_TIMER, n) }
    }

    fun clearTimer(context: Context) = NotificationManagerCompat.from(context).cancel(ID_TIMER)

    fun showUnread(context: Context, count: Int) {
        if (count <= 0) return clearUnread(context)
        if (!canPost(context)) return
        val n = NotificationCompat.Builder(context, CH_UNREAD)
            .setSmallIcon(R.drawable.lc_inbox)
            .setContentTitle(if (count == 1) "1 unread notification" else "$count unread notifications")
            .setNumber(count)
            .setBadgeIconType(NotificationCompat.BADGE_ICON_SMALL)
            .setSilent(true)
            .setAutoCancel(true)
            .setContentIntent(pending(context, 20, LaunchCommand.navigateIntent(context, "/inbox")))
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(ID_UNREAD, n) }
    }

    fun clearUnread(context: Context) = NotificationManagerCompat.from(context).cancel(ID_UNREAD)

    fun showPush(context: Context, id: Int, title: String, body: String, path: String?) {
        if (!canPost(context)) return
        val n = NotificationCompat.Builder(context, CH_ACTIVITY)
            .setSmallIcon(R.drawable.ic_mark)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(pending(context, 1000 + (id and 0xFFFF), LaunchCommand.navigateIntent(context, path ?: "/inbox")))
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(id, n) }
    }

    private fun pending(context: Context, code: Int, intent: Intent): PendingIntent =
        PendingIntent.getActivity(context, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
}
