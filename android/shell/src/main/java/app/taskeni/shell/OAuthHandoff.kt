package app.taskeni.shell

import android.net.Uri

/**
 * "Continue with Google" / "Continue with Apple" in the shell, the same hand-off as the Mac and
 * iPhone apps (apple/TaskeniKit/…/OAuthHandoff.swift):
 *
 * 1. The web app (seeing `oauth` in `TaskeniNative.features`) asks the backend to come back to
 *    `/oauth/done?path=<page>` and navigates the main frame to `<backend>/api/auth/signin/<provider>`.
 * 2. The shell stops that navigation and opens `<app>/oauth/start?u=<backend URL>` in a Custom Tab
 *    (Google refuses web views; the tab shares Chrome's Google sign-in).
 * 3. After the provider, the tab lands on `/oauth/done`, which opens
 *    `taskeni://auth-callback?path=<page>&code=<code>` (an intent filter of MainActivity).
 * 4. The shell loads `<app><page>?code=<code>` and the web app finishes with the verifier it kept
 *    (the code alone is useless).
 */
object OAuthHandoff {
    const val CALLBACK_SCHEME = "taskeni"
    const val CALLBACK_HOST = "auth-callback"
    private val codePattern = Regex("^[A-Za-z0-9_-]{1,512}$")

    fun isStart(uri: Uri): Boolean = (uri.path ?: "").startsWith("/api/auth/signin/")

    fun isCallback(uri: Uri): Boolean =
        uri.scheme?.lowercase() == CALLBACK_SCHEME && uri.host?.lowercase() == CALLBACK_HOST

    /** `<app>/oauth/start?u=<backend URL>`, everything but letters and digits percent-encoded. */
    fun startUrl(backend: Uri, config: ShellConfig): Uri =
        Uri.parse(config.appOrigin + "/oauth/start?u=" + strictEncode(backend.toString()))

    /** The page to load with the code, on the app's own origin; null without a usable code. */
    fun returnUrl(callback: Uri, config: ShellConfig): String? {
        if (!isCallback(callback)) return null
        val code = callback.getQueryParameter("code")?.takeIf { codePattern.matches(it) } ?: return null
        val path = ShellConfig.safePath(callback.getQueryParameter("path")).let { if (it == "/") "/signin" else it }
        val page = Uri.parse("http://x$path")
        val builder = Uri.parse(config.appOrigin).buildUpon().encodedPath(page.encodedPath)
        for (name in page.queryParameterNames) {
            if (name == "code") continue
            for (value in page.getQueryParameters(name)) builder.appendQueryParameter(name, value)
        }
        builder.appendQueryParameter("code", code)
        return builder.build().toString()
    }

    fun strictEncode(s: String): String = buildString {
        for (b in s.toByteArray(Charsets.UTF_8)) {
            val c = b.toInt() and 0xFF
            val ch = c.toChar()
            if (ch in 'a'..'z' || ch in 'A'..'Z' || ch in '0'..'9') append(ch) else append('%').append("%02X".format(c))
        }
    }
}
