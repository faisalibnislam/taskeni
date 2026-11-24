package app.taskeni.shell

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.edit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import okhttp3.Request

/**
 * Updates for the APK downloaded from taskeni.app/download (not from Google Play, which updates
 * itself): at most once a day the app reads `android/latest.json` (android/scripts/release-apk.sh)
 * and, when it lists a higher versionCode, posts a notification that opens the new APK's download.
 * Android then asks the person to install it over this one (same signing key).
 */
object UpdateCheck {
    const val FEED = "https://99hjnor5vkdn6n82.public.blob.vercel-storage.com/android/latest.json"
    private const val CHANNEL = "updates"
    private const val NOTIFICATION_ID = 3
    private const val DAY_MS = 24 * 60 * 60 * 1000L
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    @Serializable data class Apk(val url: String, val size: Long = 0, val sha256: String = "")
    @Serializable data class Feed(val displayVersion: String, val versionCode: Int, val apk: Apk, val minimumAndroid: String = "12")

    /** The feed is camelCase (as the download page reads it), unlike the REST API. */
    private val json = kotlinx.serialization.json.Json { ignoreUnknownKeys = true }

    fun parse(text: String): Feed = json.decodeFromString(Feed.serializer(), text)

    /** Installed from Play (or a store that updates the app): no self-updates. */
    fun installedFromStore(context: Context): Boolean = runCatching {
        val installer = context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName
        installer == "com.android.vending" || installer == "com.google.android.feedback"
    }.getOrDefault(false)

    /** The feed's APK if it is newer than this build and served from the Taskeni download store. */
    fun newer(feed: Feed, currentCode: Int): Apk? =
        feed.apk.takeIf { feed.versionCode > currentCode && it.url.startsWith("https://99hjnor5vkdn6n82.public.blob.vercel-storage.com/android/") }

    fun checkSoon(context: Context) {
        if (BuildConfig.DEBUG || installedFromStore(context)) return
        val prefs = context.getSharedPreferences("updates", Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        if (now - prefs.getLong("checkedAt", 0) < DAY_MS) return
        scope.launch {
            runCatching {
                val text = TaskeniApi.sharedClient.newCall(Request.Builder().url(FEED).header("Cache-Control", "no-cache").build()).execute().use {
                    if (!it.isSuccessful) error("HTTP ${it.code}")
                    it.body.string()
                }
                val feed = parse(text)
                prefs.edit { putLong("checkedAt", now) }
                val apk = newer(feed, BuildConfig.VERSION_CODE) ?: return@launch
                if (prefs.getInt("notifiedCode", 0) == feed.versionCode) return@launch
                notify(context, feed.displayVersion, apk.url)
                prefs.edit { putInt("notifiedCode", feed.versionCode) }
            }
        }
    }

    private fun notify(context: Context, version: String, url: String) {
        if (!ShellNotifications.canPost(context)) return
        context.getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel(CHANNEL, "App updates", NotificationManager.IMPORTANCE_DEFAULT))
        val open = PendingIntent.getActivity(
            context, 30, Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val n = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_mark)
            .setContentTitle("Taskeni $version is available")
            .setContentText("Tap to download the update, then open it to install.")
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, n) }
    }
}
