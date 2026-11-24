package app.taskeni.shell.push

import android.content.Context
import android.util.Log
import app.taskeni.shell.BuildConfig
import app.taskeni.shell.DeviceStore
import app.taskeni.shell.LaunchCommand
import app.taskeni.shell.ShellNotifications
import app.taskeni.shell.TaskeniApi
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await

/**
 * Push through Firebase Cloud Messaging, set up without the google-services plugin: the Firebase
 * values come from `android/shell/google-services.json` at build time (BuildConfig). Without that
 * file [isConfigured] is false and nothing here runs, so the app builds and works without push.
 *
 * The token is sent to the server (`POST /api/v1/devices/push`, platform `android`) once the device
 * is linked; the server accepts it once it sends FCM (a later change in convex/, through the web
 * session). Until then the call fails quietly and is retried on the next launch.
 */
object Push {
    private const val TAG = "TaskeniPush"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    val isConfigured: Boolean
        get() = BuildConfig.FIREBASE_APP_ID.isNotEmpty() && BuildConfig.FIREBASE_API_KEY.isNotEmpty() && BuildConfig.FIREBASE_PROJECT_ID.isNotEmpty()

    fun init(context: Context) {
        if (!isConfigured || FirebaseApp.getApps(context).isNotEmpty()) return
        val options = FirebaseOptions.Builder()
            .setApplicationId(BuildConfig.FIREBASE_APP_ID)
            .setApiKey(BuildConfig.FIREBASE_API_KEY)
            .setProjectId(BuildConfig.FIREBASE_PROJECT_ID)
            .setGcmSenderId(BuildConfig.FIREBASE_SENDER_ID)
            .build()
        runCatching { FirebaseApp.initializeApp(context, options) }.onFailure { Log.w(TAG, "Firebase init failed", it) }
    }

    /** Registers this device's token with the server if it changed (called after a `link`). */
    fun register(context: Context, store: DeviceStore = DeviceStore(context)) {
        if (!isConfigured) return
        scope.launch {
            val link = store.link ?: return@launch
            runCatching {
                val token = FirebaseMessaging.getInstance().token.await()
                if (token != store.pushRegistered) {
                    TaskeniApi(link).registerPush(token)
                    store.pushRegistered = token
                }
            }.onFailure { Log.i(TAG, "Push registration not accepted yet: ${it.message}") }
        }
    }

    fun unregister() {
        if (!isConfigured) return
        runCatching { FirebaseMessaging.getInstance().deleteToken() }
    }
}

/**
 * Receives FCM messages while the app is in the foreground (in the background Android shows the
 * notification itself, and a tap opens the app with the data as extras: [LaunchCommand.from]).
 * The relay (src/server/fcm.ts) sends `notification { title, body }` and `data { url, tag?, badge?, taskKey? }`,
 * `url` being an app path such as `/b/<board>/t/<task>`.
 */
class TaskeniMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        DeviceStore(this).pushRegistered = null
        Push.register(this)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val title = message.notification?.title ?: data["title"] ?: "Taskeni"
        val body = message.notification?.body ?: data["body"] ?: ""
        val id = (data["tag"] ?: message.messageId ?: title + body).hashCode()
        ShellNotifications.showPush(this, id, title, body, LaunchCommand.pushPath(data["url"] ?: data["path"]))
        data["badge"]?.toIntOrNull()?.let { DeviceStore(this).badge = it }
    }
}
