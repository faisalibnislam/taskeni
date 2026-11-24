package app.taskeni.shell

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put

/**
 * The bridge between the web app and this shell, as docs/CROSS_PLATFORM.md › The bridge:
 *
 * - Shell → page, before any page script: `window.TaskeniNative = { platform: 'android', version,
 *   deviceId, deviceName, linkedWorkspaceId, features }` ([documentStartScript], injected with
 *   `WebViewCompat.addDocumentStartJavaScript` for the app origin only).
 * - Page → shell: `window.taskeniAndroid.postMessage(JSON.stringify(msg))` (a
 *   `WebViewCompat.addWebMessageListener` named [LISTENER], allowed for the app origin only),
 *   parsed by [parse].
 * - Shell → page later: `window.dispatchEvent(new CustomEvent('taskeni-native', { detail }))`
 *   ([eventScript]); the script returns `detail.handled`, so the shell can fall back (load the page).
 */
object Bridge {
    const val LISTENER = "taskeniAndroid"
    const val EVENT = "taskeni-native"

    /** What this shell can do, read by the web app (AuthScreen: `oauth` = sign in through the shell). */
    val FEATURES = listOf("oauth", "share", "widgets", "shortcuts", "push", "downloads", "safeArea")

    private val json = Json { ignoreUnknownKeys = true; isLenient = false }

    data class Identity(
        val version: String,
        val deviceId: String,
        val deviceName: String,
        val linkedWorkspaceId: String?,
    )

    /**
     * Runs before the page's own scripts on every app-origin document. Besides `TaskeniNative`, it
     * keeps `--taskeni-safe-*` CSS variables (the system bar and cutout insets, in CSS px) on
     * `<html>`, for pages that want them where `env(safe-area-inset-*)` is zero, and turns blob:
     * downloads (which Android's DownloadManager can't fetch) into a message with the bytes.
     */
    fun documentStartScript(id: Identity, insets: SafeArea = SafeArea.ZERO): String {
        val native = buildJsonObject {
            put("platform", "android")
            put("version", id.version)
            put("deviceId", id.deviceId)
            put("deviceName", id.deviceName)
            put("linkedWorkspaceId", id.linkedWorkspaceId)
            put("features", buildJsonArray { FEATURES.forEach { add(JsonPrimitive(it)) } })
        }
        return """
            (function () {
              var n = $native;
              try { Object.defineProperty(window, 'TaskeniNative', { value: Object.freeze(n), configurable: false, writable: false }); }
              catch (e) { window.TaskeniNative = n; }
              ${safeAreaScript(insets)}
              // The name in <a download="…">, which Android's download listener doesn't get for blob: URLs.
              var names = {};
              document.addEventListener('click', function (e) {
                var a = e.target && e.target.closest && e.target.closest('a[download]');
                if (a && a.href) names[a.href] = a.getAttribute('download') || '';
              }, true);
              // Back on Android closes an open dialog or sheet first: tell the shell when one is open.
              var overlayOpen = null;
              var checkOverlay = function () {
                var open = !!document.querySelector('[role="dialog"], [role="alertdialog"], [aria-modal="true"]');
                if (open !== overlayOpen) {
                  overlayOpen = open;
                  window.$LISTENER.postMessage(JSON.stringify({ type: 'androidOverlay', open: open }));
                }
              };
              var startObserver = function () {
                checkOverlay();
                new MutationObserver(checkOverlay).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['role', 'aria-modal'] });
              };
              if (document.documentElement) startObserver(); else document.addEventListener('DOMContentLoaded', startObserver, { once: true });
              window.__taskeniAndroidDownload = function (url, name) {
                name = names[url] || name;
                fetch(url).then(function (r) { return r.blob(); }).then(function (b) {
                  var fr = new FileReader();
                  fr.onload = function () {
                    window.$LISTENER.postMessage(JSON.stringify({ type: 'androidDownload', name: name || '', mime: b.type || '', data: String(fr.result) }));
                  };
                  fr.readAsDataURL(b);
                });
              };
            })();
        """.trimIndent()
    }

    /** Sets `--taskeni-safe-top/right/bottom/left` (CSS px) on `<html>`, now or once it exists. */
    fun safeAreaScript(a: SafeArea): String = """
        (function (t, r, b, l) {
          var set = function () {
            var s = document.documentElement && document.documentElement.style; if (!s) return false;
            s.setProperty('--taskeni-safe-top', t + 'px'); s.setProperty('--taskeni-safe-right', r + 'px');
            s.setProperty('--taskeni-safe-bottom', b + 'px'); s.setProperty('--taskeni-safe-left', l + 'px');
            return true;
          };
          if (!set()) document.addEventListener('DOMContentLoaded', set, { once: true });
        })(${a.top}, ${a.right}, ${a.bottom}, ${a.left});
    """.trimIndent()

    /** Dispatches a `taskeni-native` event; evaluates to `true` if a listener handled it. */
    fun eventScript(detail: JsonObject): String =
        "(function(){var d=$detail;window.dispatchEvent(new CustomEvent('$EVENT',{detail:d}));return d.handled===true;})()"

    fun navigateEvent(path: String): JsonObject = buildJsonObject { put("type", "navigate"); put("path", ShellConfig.safePath(path)) }
    /** Closes the page's open dialog or sheet the way a keyboard does: Escape. */
    const val ESCAPE_SCRIPT = "(function(){var t=document.activeElement||document.body;var o={key:'Escape',code:'Escape',keyCode:27,which:27,bubbles:true,cancelable:true};t.dispatchEvent(new KeyboardEvent('keydown',o));t.dispatchEvent(new KeyboardEvent('keyup',o));})()"

    fun simpleEvent(type: String): JsonObject = buildJsonObject { put("type", type) }
    fun stopTimerEvent(taskKey: String?): JsonObject = buildJsonObject { put("type", "stopTimer"); if (taskKey != null) put("taskKey", taskKey) }

    /** Parses one message from the page; null for anything malformed or unknown. */
    fun parse(raw: String): BridgeMessage? {
        val obj = runCatching { json.parseToJsonElement(raw).jsonObject }.getOrNull() ?: return null
        return when (obj.str("type")) {
            "link" -> {
                val token = obj.str("token")?.takeIf { it.isNotBlank() } ?: return null
                val apiBase = obj.str("apiBase")?.takeIf { isAcceptableApiBase(it) } ?: return null
                BridgeMessage.Link(token, apiBase.trimEnd('/'), obj.str("workspaceId"), obj.str("workspaceName").orEmpty(), obj.str("userName").orEmpty())
            }
            "unlinked" -> BridgeMessage.Unlinked
            "timer" -> when (obj.str("state")) {
                "started" -> {
                    val key = obj.str("taskKey") ?: return null
                    BridgeMessage.TimerStarted(key, obj.str("taskTitle").orEmpty(), obj.str("boardName").orEmpty(), obj.long("startedAt") ?: return null)
                }
                "stopped" -> BridgeMessage.TimerStopped(obj.str("taskKey"))
                else -> null
            }
            "badge" -> BridgeMessage.Badge((obj["count"] as? JsonPrimitive)?.intOrNull?.coerceIn(0, 9999) ?: return null)
            "boards" -> {
                val boards = (obj["boards"] as? JsonArray)?.mapNotNull { el ->
                    val b = el as? JsonObject ?: return@mapNotNull null
                    val id = b.str("id") ?: return@mapNotNull null
                    BridgeMessage.BoardRef(id, b.str("name").orEmpty(), b.str("color"), b.str("section"))
                }.orEmpty()
                BridgeMessage.Boards(obj.str("workspaceId"), boards)
            }
            "shell" -> BridgeMessage.Shell(obj.str("version"))
            "androidOverlay" -> BridgeMessage.Overlay((obj["open"] as? JsonPrimitive)?.booleanOrNull ?: return null)
            "androidDownload" -> {
                val data = obj.str("data") ?: return null
                BridgeMessage.Download(obj.str("name").orEmpty(), obj.str("mime").orEmpty(), data)
            }
            else -> null
        }
    }

    /** API bases the page may hand us: https anywhere, http only for the emulator's host and localhost. */
    fun isAcceptableApiBase(s: String): Boolean {
        val lower = s.lowercase()
        if (lower.startsWith("https://")) return lower.length > "https://".length
        return lower.startsWith("http://10.0.2.2") || lower.startsWith("http://localhost") || lower.startsWith("http://127.0.0.1")
    }

    private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
    private fun JsonObject.long(key: String): Long? = (this[key] as? JsonPrimitive)?.let { it.longOrNull ?: it.doubleOrNull?.toLong() }

}

sealed interface BridgeMessage {
    data class Link(val token: String, val apiBase: String, val workspaceId: String?, val workspaceName: String, val userName: String) : BridgeMessage
    data object Unlinked : BridgeMessage
    data class TimerStarted(val taskKey: String, val taskTitle: String, val boardName: String, val startedAt: Long) : BridgeMessage
    data class TimerStopped(val taskKey: String?) : BridgeMessage
    data class Badge(val count: Int) : BridgeMessage
    data class BoardRef(val id: String, val name: String, val color: String?, val section: String?)
    data class Boards(val workspaceId: String?, val boards: List<BoardRef>) : BridgeMessage
    data class Shell(val version: String?) : BridgeMessage
    data class Download(val name: String, val mime: String, val dataUrl: String) : BridgeMessage
    /** A dialog or sheet opened or closed in the page (Back closes it first). */
    data class Overlay(val open: Boolean) : BridgeMessage
}

/** System bar, cutout and fold-free insets in CSS pixels (dp). */
data class SafeArea(val top: Int, val right: Int, val bottom: Int, val left: Int) {
    companion object { val ZERO = SafeArea(0, 0, 0, 0) }
}
