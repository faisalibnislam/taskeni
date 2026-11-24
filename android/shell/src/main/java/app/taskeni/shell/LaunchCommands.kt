package app.taskeni.shell

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri

/**
 * What an intent asks the shell to do. MainActivity is exported (launcher, App Links, taskeni://), so
 * everything is validated here: paths stay on the app's own origin ([ShellConfig.safePath]), and
 * stopping the timer is accepted only through the non-exported [INTERNAL] alias, which only this
 * app's widgets and notifications can target.
 */
sealed interface LaunchCommand {
    data class Navigate(val path: String) : LaunchCommand
    data object NewTask : LaunchCommand
    data class StopTimer(val taskKey: String?) : LaunchCommand
    /** `taskeni://auth-callback…`: load this app page (with the sign-in code). */
    data class OAuthReturn(val url: String) : LaunchCommand
    /** A sign-in callback without a usable code. */
    data object OAuthFailed : LaunchCommand

    companion object {
        const val ACTION_NAVIGATE = "app.taskeni.shell.NAVIGATE"
        const val ACTION_NEW_TASK = "app.taskeni.shell.NEW_TASK"
        const val ACTION_STOP_TIMER = "app.taskeni.shell.STOP_TIMER"
        const val EXTRA_PATH = "path"
        const val EXTRA_TASK_KEY = "taskKey"
        /** FCM data key for the page a push opens. */
        const val EXTRA_PUSH_URL = "url"

        /** A push's `url` (an app path, or a full app URL) as a safe app path. */
        fun pushPath(url: String?): String? {
            if (url.isNullOrBlank()) return null
            if (url.startsWith("/")) return ShellConfig.safePath(url)
            val u = Uri.parse(url)
            return if (u.scheme == "https" && u.host == "app.taskeni.app") ShellConfig.safePath((u.encodedPath ?: "/") + (u.encodedQuery?.let { "?$it" } ?: "")) else null
        }
        /** The non-exported activity-alias for the app's own widgets, notifications and shortcuts. */
        const val INTERNAL = "app.taskeni.shell.InternalLaunch"

        fun from(intent: Intent?, config: ShellConfig): LaunchCommand? {
            intent ?: return null
            val internal = intent.component?.className == INTERNAL
            // A tap on a push notification Android showed while the app was in the background:
            // the launcher intent carries the FCM data (url = an app path).
            if (intent.action == Intent.ACTION_MAIN || intent.action == null) {
                intent.getStringExtra(EXTRA_PUSH_URL)?.let { return Navigate(pushPath(it) ?: "/inbox") }
            }
            return when (intent.action) {
                ACTION_NAVIGATE -> Navigate(ShellConfig.safePath(intent.getStringExtra(EXTRA_PATH)))
                ACTION_NEW_TASK -> NewTask
                ACTION_STOP_TIMER -> if (internal) StopTimer(intent.getStringExtra(EXTRA_TASK_KEY)) else null
                Intent.ACTION_VIEW -> intent.data?.let { fromUri(it, config) }
                else -> null
            }
        }

        fun fromUri(uri: Uri, config: ShellConfig): LaunchCommand? = when {
            OAuthHandoff.isCallback(uri) -> OAuthHandoff.returnUrl(uri, config)?.let { OAuthReturn(it) } ?: OAuthFailed
            uri.scheme == "taskeni" -> when (uri.host) {
                "add", "new" -> NewTask
                "open" -> Navigate(ShellConfig.safePath(uri.getQueryParameter("path")))
                else -> Navigate("/")
            }
            // App Links: https://app.taskeni.app/… opens that page in the app.
            config.isAppOrigin(uri) -> Navigate(ShellConfig.safePath((uri.encodedPath ?: "/") + (uri.encodedQuery?.let { "?$it" } ?: "")))
            else -> null
        }

        /** An explicit intent for the app's own surfaces (widgets, notifications, shortcuts). */
        fun internalIntent(context: Context, action: String): Intent =
            Intent(action).setComponent(ComponentName(context.packageName, INTERNAL))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)

        fun navigateIntent(context: Context, path: String): Intent =
            internalIntent(context, ACTION_NAVIGATE).putExtra(EXTRA_PATH, ShellConfig.safePath(path))
    }
}
