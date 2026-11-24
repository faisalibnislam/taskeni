package app.taskeni.shell

import android.net.Uri

/**
 * Where the shell's web view is allowed to go, and what happens to every other link. Pure (no
 * Android state beyond [Uri]), so the rules are unit-tested.
 *
 * - The web app's own origin ([appOrigin], https://app.taskeni.app) loads in the web view.
 * - The backend's OAuth start (`/api/auth/signin/<provider>`) runs in a Custom Tab, because Google
 *   refuses sign-in inside web views (see [OAuthHandoff]).
 * - Other http(s) links open in a Custom Tab; mailto:, tel:, sms: and geo: go to the system.
 * - Everything else (javascript:, file:, content:, intent:, data: …) is refused.
 */
class ShellConfig(appUrl: String) {
    /** "https://app.taskeni.app": scheme, host and port only. */
    val appOrigin: String = origin(Uri.parse(appUrl)) ?: error("Bad app URL: $appUrl")
    val appUri: Uri = Uri.parse(appOrigin)

    fun isAppOrigin(uri: Uri): Boolean = origin(uri) == appOrigin

    /** A page of the web app, from a path that starts with one slash ("/b/abc"). */
    fun appUrl(path: String): String = appOrigin + safePath(path)

    companion object {
        fun origin(uri: Uri): String? {
            val scheme = uri.scheme?.lowercase() ?: return null
            if (scheme != "https" && scheme != "http") return null
            val host = uri.host?.lowercase()?.takeIf { it.isNotEmpty() } ?: return null
            val port = uri.port
            val defaultPort = if (scheme == "https") 443 else 80
            return if (port == -1 || port == defaultPort) "$scheme://$host" else "$scheme://$host:$port"
        }

        /** "/x" stays; anything that isn't a same-origin path ("//evil", "https:…", "") becomes "/". */
        fun safePath(path: String?): String {
            if (path.isNullOrEmpty() || !path.startsWith("/") || path.startsWith("//") || path.contains('\\')) return "/"
            return path
        }
    }
}

sealed interface LinkAction {
    /** Let the web view load it. */
    data object Load : LinkAction
    /** "Continue with Google/Apple": run it in a Custom Tab through the web app's /oauth/start. */
    data class OAuth(val startUrl: Uri) : LinkAction
    /** Another website: a Custom Tab over the app. */
    data class External(val uri: Uri) : LinkAction
    /** mailto:, tel:, sms:, geo: — the system picks the app. */
    data class System(val uri: Uri) : LinkAction
    /** The shell's own offline page asks to try again. */
    data object Retry : LinkAction
    data object Block : LinkAction
}

object Links {
    private val systemSchemes = setOf("mailto", "tel", "sms", "geo")

    fun classify(uri: Uri, config: ShellConfig): LinkAction {
        val scheme = uri.scheme?.lowercase()
        return when {
            scheme == RETRY_SCHEME -> LinkAction.Retry
            scheme == "https" || scheme == "http" -> when {
                config.isAppOrigin(uri) -> LinkAction.Load
                OAuthHandoff.isStart(uri) -> LinkAction.OAuth(OAuthHandoff.startUrl(uri, config))
                // http links leave the app over https where the site allows it; plain http only for local hosts.
                scheme == "http" && !isLocal(uri) -> LinkAction.External(uri.buildUpon().scheme("https").build())
                else -> LinkAction.External(uri)
            }
            scheme in systemSchemes -> LinkAction.System(uri)
            else -> LinkAction.Block
        }
    }

    private fun isLocal(uri: Uri): Boolean {
        val host = uri.host ?: return false
        return host == "localhost" || host == "10.0.2.2" || host == "127.0.0.1" || host.endsWith(".local")
    }

    /** The offline page's "Try again" link. */
    const val RETRY_SCHEME = "taskeni-shell"
}
