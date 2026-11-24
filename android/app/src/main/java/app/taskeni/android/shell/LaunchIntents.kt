package app.taskeni.android.shell

import android.content.Intent
import android.net.Uri

/**
 * Reads what launched the app. MainActivity is exported (launcher, `taskeni://` links, Share), so every
 * field here comes from an untrusted caller: only known routes, known hosts and bounded plain text get
 * through; anything else is dropped.
 */
data class ParsedLaunch(
    /** Start the on-device demo (Debug and benchmark builds only). */
    val demo: Boolean = false,
    /** Where to go, if anywhere. */
    val request: LaunchRequest? = null,
    /** A browser sign-in callback for whichever sign-in screen is waiting. */
    val oauthCallback: Uri? = null,
)

object LaunchIntents {
    private val ID = Regex("^[A-Za-z0-9_-]{1,64}$")
    private val SECTION = Regex("^[a-z][a-z0-9.-]{0,39}$")
    private const val MAX_TEXT = 2_000
    private const val MAX_CALLBACK = 4_096

    /** The hosts of `taskeni://` links the app answers to. */
    private val OAUTH_HOSTS = setOf("auth-callback", "integration-done")

    fun parse(intent: Intent?, demoAllowed: Boolean): ParsedLaunch {
        intent ?: return ParsedLaunch()
        // Reopened from Recents: the original link was already handled (or is stale).
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return ParsedLaunch()
        // A malformed parcel from another app can throw while extras are read; ignore the intent.
        return runCatching { parseUnsafe(intent, demoAllowed) }.getOrDefault(ParsedLaunch())
    }

    private fun parseUnsafe(intent: Intent, demoAllowed: Boolean): ParsedLaunch {
        var request: LaunchRequest? = null
        var oauth: Uri? = null
        val demo = demoAllowed && intent.getBooleanExtra("demo", false)
        if (demoAllowed) {
            intent.getStringExtra("section")?.takeIf { SECTION.matches(it) }?.let { request = LaunchRequest.Section(it) }
        }
        intent.getStringExtra("path")?.let { safePath(it) }?.let { request = LaunchRequest.Path(it) }
        val uri = intent.data
        if (intent.action == Intent.ACTION_VIEW && uri != null && uri.scheme == "taskeni") {
            when (uri.host) {
                in OAUTH_HOSTS -> if (uri.toString().length <= MAX_CALLBACK) oauth = uri
                "add" -> request = LaunchRequest.QuickAdd(cleanText(uri.getQueryParameter("title")))
                "task" -> uri.lastPathSegment?.takeIf { ID.matches(it) }?.let { request = LaunchRequest.Path("/t/$it") }
            }
        }
        if (intent.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val text = cleanText(intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString())
            if (text != null) request = LaunchRequest.QuickAdd(text)
        }
        return ParsedLaunch(demo, request, oauth)
    }

    /**
     * A web-style in-app path, canonical, or null when it isn't one the app knows:
     * `/t/<task>`, `/b/<board>`, `/b/<board>/t/<task>`, `/inbox`, `/settings`.
     */
    fun safePath(raw: String): String? {
        if (raw.length > 256) return null
        val parts = raw.trim().trim('/').split('/')
        return when {
            parts.size == 2 && parts[0] == "t" && ID.matches(parts[1]) -> "/t/${parts[1]}"
            parts.size == 2 && parts[0] == "b" && ID.matches(parts[1]) -> "/b/${parts[1]}"
            parts.size == 4 && parts[0] == "b" && ID.matches(parts[1]) && parts[2] == "t" && ID.matches(parts[3]) -> "/b/${parts[1]}/t/${parts[3]}"
            parts.size == 1 && parts[0] == "inbox" -> "/inbox"
            parts.size == 1 && parts[0] == "settings" -> "/settings"
            else -> null
        }
    }

    /** Shared or linked text for Quick add: plain, bounded, no control characters; null when empty. */
    fun cleanText(raw: String?): String? {
        raw ?: return null
        val text = raw.filter { it == '\n' || it == '\t' || !it.isISOControl() }.trim().take(MAX_TEXT)
        return text.ifEmpty { null }
    }
}
