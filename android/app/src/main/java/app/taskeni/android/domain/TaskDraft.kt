package app.taskeni.android.domain

import java.net.URI
import java.net.URISyntaxException
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// Port of apple/TaskeniKit/Sources/TaskeniKit/QuickAdd/TaskDraft.swift plus the `NewTask` body from
// API/Models.swift: the POST /tasks body, shared-content drafts, and `taskeni://` deep links.

/** Body for POST /api/v1/tasks. Empty lists and priority "none" are left out of the JSON, like the Swift encoder. */
data class NewTask(
    val board: String,
    val list: String? = null,
    val title: String,
    val description: String? = null,
    val assignees: List<String>? = null,
    val dueDate: String? = null,
    val dueTime: String? = null,
    val priority: String? = null,
    val labels: List<String>? = null,
    /**
     * Picked once per task and resent on every retry of it: the server answers a repeat with the
     * task it already created (a create whose response was lost never makes a second task).
     */
    val clientKey: String? = null,
) {
    /** The JSON body as an ordered map with the server's snake_case keys; absent fields are omitted. */
    fun toBody(): Map<String, Any> = buildMap {
        put("board", board)
        list?.let { put("list", it) }
        put("title", title)
        description?.let { put("description", it) }
        assignees?.takeIf { it.isNotEmpty() }?.let { put("assignees", it) }
        dueDate?.let { put("due_date", it) }
        dueTime?.let { put("due_time", it) }
        priority?.takeIf { it != "none" }?.let { put("priority", it) }
        labels?.takeIf { it.isNotEmpty() }?.let { put("labels", it) }
        clientKey?.let { put("client_key", it) }
    }

    /** [toBody] as a kotlinx.serialization JSON object, ready to send. */
    fun toJson(): JsonObject = JsonObject(
        toBody().mapValues { (_, v) ->
            when (v) {
                is List<*> -> JsonArray(v.map { JsonPrimitive(it as String) })
                else -> JsonPrimitive(v as String)
            }
        },
    )

    companion object {
        /**
         * The POST /tasks body for a parsed quick-add line. Repeat rules aren't part of the REST API;
         * the first occurrence becomes the due date (set the repeat in the app).
         */
        fun fromParsed(p: QuickAddResult, board: String, list: String? = null, description: String? = null): NewTask = NewTask(
            board = board,
            list = list,
            title = p.title,
            description = description,
            assignees = p.assigneeIds.ifEmpty { null },
            dueDate = p.dueDate,
            dueTime = p.dueTime,
            priority = if (p.priority == QuickAddPriority.NONE) null else p.priority.raw,
            labels = p.labelIds.ifEmpty { null },
        )
    }
}

data class SharedDraft(val title: String, val description: String)

/** Turns what another app shared (page title, text, URL) into a task title and description. */
object SharedContent {
    // CharacterSet.newlines: U+000A–U+000D, U+0085, U+2028, U+2029.
    private val NEWLINES = Regex("[\n\u000B\u000C\r\u0085  ]")

    /** CharacterSet.whitespaces: horizontal whitespace (space, tab, Unicode space separators). */
    private fun Char.isHorizontalSpace(): Boolean = this == '\t' || Character.getType(this) == Character.SPACE_SEPARATOR.toInt()

    private fun String.trimSpaces(): String = trim { it.isHorizontalSpace() }

    fun draft(title: String?, text: String?, url: String?): SharedDraft {
        val cleanTitle = title?.trim() ?: ""
        val lines = (text ?: "").split(NEWLINES)
        val firstLineIndex = lines.indexOfFirst { it.trimSpaces().isNotEmpty() }.takeIf { it >= 0 }
        val firstLine = firstLineIndex?.let { lines[it].trimSpaces() } ?: ""

        var taskTitle = cleanTitle
        var rest: List<String> = emptyList()
        if (taskTitle.isEmpty()) {
            taskTitle = firstLine
            if (firstLineIndex != null) rest = lines.drop(firstLineIndex + 1)
        } else if (!text.isNullOrEmpty() && text.trim() != cleanTitle) {
            rest = lines
        }
        if (taskTitle.isEmpty() && url != null) taskTitle = hostOf(url)?.let { "Read $it" } ?: url
        if (taskTitle.isEmpty()) taskTitle = "Shared item"
        if (taskTitle.length > 500) {
            // Swift cuts at 497 characters; don't split a surrogate pair.
            var cut = 497
            if (Character.isHighSurrogate(taskTitle[cut - 1])) cut -= 1
            taskTitle = taskTitle.substring(0, cut) + "…"
        }

        val description = mutableListOf<String>()
        if (url != null) description += url
        val restText = rest.joinToString("\n").trim()
        if (restText.isNotEmpty() && restText != url) description += restText
        return SharedDraft(taskTitle, description.joinToString("\n\n"))
    }

    private fun hostOf(url: String): String? = DeepLinkUri.parse(url)?.host?.takeIf { it.isNotEmpty() }
}

/** `taskeni://` links the app understands (share hand-off, notifications, shortcuts). */
sealed interface DeepLink {
    /** Create a task on the default board (from the share sheet). */
    data class AddTask(val title: String, val description: String? = null) : DeepLink

    /** Open a task by key (TSK-42) or id. */
    data class OpenTask(val key: String) : DeepLink

    /** Open a path of the web app (/b/…/t/…). */
    data class OpenPath(val path: String) : DeepLink

    data object QuickAdd : DeepLink

    /** The link as a URL string, e.g. "taskeni://add?title=Buy%20milk". */
    val url: String
        get() = when (this) {
            is AddTask -> buildUrl("add", listOf("title" to title) + (description?.let { listOf("description" to it) } ?: emptyList()))
            is OpenTask -> buildUrl("task", listOf("key" to key))
            is OpenPath -> buildUrl("open", listOf("path" to path))
            QuickAdd -> buildUrl("quick-add", emptyList())
        }

    companion object {
        const val SCHEME = "taskeni"

        /** Parses a `taskeni://` link; null for other schemes, unknown hosts or missing values. */
        fun parse(url: String): DeepLink? {
            val u = DeepLinkUri.parse(url) ?: return null
            if (u.scheme?.lowercase() != SCHEME) return null
            val q = LinkedHashMap<String, String>()
            for ((name, value) in u.queryItems) q.putIfAbsent(name, value ?: "")
            return when (u.host?.lowercase()) {
                "add" -> {
                    val title = q["title"]?.trim()
                    if (title.isNullOrEmpty()) return null
                    AddTask(title, q["description"]?.ifEmpty { null })
                }
                "task" -> {
                    val key = q["key"] ?: u.path.trim('/')
                    if (key.isEmpty()) null else OpenTask(key)
                }
                "open" -> {
                    val path = q["path"]
                    if (path == null || !path.startsWith("/") || path.startsWith("//")) null else OpenPath(path)
                }
                "quick-add" -> QuickAdd
                else -> null
            }
        }

        private fun buildUrl(host: String, query: List<Pair<String, String>>): String {
            val sb = StringBuilder("$SCHEME://$host")
            if (query.isNotEmpty()) {
                sb.append('?')
                sb.append(query.joinToString("&") { (k, v) -> DeepLinkUri.encodeQueryPart(k) + "=" + DeepLinkUri.encodeQueryPart(v) })
            }
            return sb.toString()
        }
    }
}

/** The bits of URLComponents that DeepLink and SharedContent need, on java.net.URI. */
internal class DeepLinkUri private constructor(
    val scheme: String?,
    val host: String?,
    /** Percent-decoded path ("" when there is none). */
    val path: String,
    /** Query items in order; a name without "=" has a null value. "+" is not a space. */
    val queryItems: List<Pair<String, String?>>,
) {
    companion object {
        private const val HEX = "0123456789ABCDEF"

        // RFC 3986 unreserved characters plus what URLComponents leaves alone in a query item:
        // urlQueryAllowed minus "&" and "=" (so "+", "/", "?" stay as they are, like on iOS).
        private val QUERY_PART_ALLOWED: Set<Char> =
            (('A'..'Z') + ('a'..'z') + ('0'..'9') + "-._~!$'()*+,;:@/?".toList()).toSet()

        // Characters that may appear literally in a URI (anything else gets percent-encoded before parsing,
        // like URL(string:) does on iOS 17+).
        private val URI_ALLOWED: Set<Char> =
            (('A'..'Z') + ('a'..'z') + ('0'..'9') + "-._~:/?#[]@!$&'()*+,;=%".toList()).toSet()

        fun encodeQueryPart(s: String): String = percentEncode(s, QUERY_PART_ALLOWED)

        /** UTF-8 percent-encoding of every character outside [allowed]. */
        private fun percentEncode(s: String, allowed: Set<Char>): String {
            val sb = StringBuilder()
            for (b in s.toByteArray(Charsets.UTF_8)) {
                val c = (b.toInt() and 0xFF).toChar()
                if (b >= 0 && c in allowed) {
                    sb.append(c)
                } else {
                    sb.append('%').append(HEX[(b.toInt() shr 4) and 0xF]).append(HEX[b.toInt() and 0xF])
                }
            }
            return sb.toString()
        }

        /** Decodes %XX sequences as UTF-8; null when they're malformed (URLComponents gives nil too). */
        fun percentDecode(s: String): String? {
            if ('%' !in s) return s
            val bytes = java.io.ByteArrayOutputStream()
            var i = 0
            while (i < s.length) {
                val c = s[i]
                if (c == '%') {
                    if (i + 2 >= s.length) return null
                    val hi = Character.digit(s[i + 1], 16)
                    val lo = Character.digit(s[i + 2], 16)
                    if (hi < 0 || lo < 0) return null
                    bytes.write(hi * 16 + lo)
                    i += 3
                } else {
                    bytes.write(c.toString().toByteArray(Charsets.UTF_8))
                    i += 1
                }
            }
            return try {
                Charsets.UTF_8.newDecoder()
                    .onMalformedInput(CodingErrorAction.REPORT)
                    .onUnmappableCharacter(CodingErrorAction.REPORT)
                    .decode(ByteBuffer.wrap(bytes.toByteArray()))
                    .toString()
            } catch (_: CharacterCodingException) {
                null
            }
        }

        fun parse(url: String): DeepLinkUri? {
            val uri = try {
                URI(url)
            } catch (_: URISyntaxException) {
                try {
                    URI(percentEncode(url, URI_ALLOWED))
                } catch (_: URISyntaxException) {
                    return null
                }
            }
            val items = uri.rawQuery?.let { raw ->
                if (raw.isEmpty()) {
                    emptyList()
                } else {
                    raw.split('&').map { part ->
                        val eq = part.indexOf('=')
                        if (eq < 0) {
                            (percentDecode(part) ?: part) to null
                        } else {
                            (percentDecode(part.substring(0, eq)) ?: part.substring(0, eq)) to percentDecode(part.substring(eq + 1))
                        }
                    }
                }
            } ?: emptyList()
            return DeepLinkUri(
                scheme = uri.scheme,
                host = uri.host ?: uri.rawAuthority?.substringAfterLast('@')?.substringBefore(':'),
                path = uri.rawPath?.let { percentDecode(it) ?: it } ?: "",
                queryItems = items,
            )
        }
    }
}
