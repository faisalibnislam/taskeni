package app.taskeni.shell

import android.app.DownloadManager
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import android.util.Base64
import android.webkit.CookieManager
import android.webkit.MimeTypeMap
import android.webkit.URLUtil
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Files the web app downloads (attachments, exports) go to the Downloads folder:
 * - http(s) URLs through DownloadManager, with the page's cookies and user agent;
 * - blob: and data: URLs (exports built in the page) as bytes over the bridge, written with MediaStore.
 * No storage permission is needed for either on Android 10 and later.
 */
object Downloads {
    fun enqueue(context: Context, url: String, userAgent: String, contentDisposition: String?, mimeType: String?): String {
        val name = fileName(url, contentDisposition, mimeType)
        val req = DownloadManager.Request(Uri.parse(url))
            .setTitle(name)
            .setMimeType(mimeType)
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            .setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name)
            .addRequestHeader("User-Agent", userAgent)
        CookieManager.getInstance().getCookie(url)?.let { req.addRequestHeader("Cookie", it) }
        context.getSystemService(DownloadManager::class.java).enqueue(req)
        return name
    }

    /** Saves a `data:` URL; returns the file name, or null if it couldn't be decoded or written. */
    suspend fun saveDataUrl(context: Context, dataUrl: String, suggestedName: String, mime: String): String? = withContext(Dispatchers.IO) {
        val decoded = decodeDataUrl(dataUrl) ?: return@withContext null
        val type = mime.ifBlank { decoded.first }.ifBlank { "application/octet-stream" }
        val name = sanitize(suggestedName).ifBlank { "Taskeni download" }.let { n ->
            if (n.contains('.')) n else MimeTypeMap.getSingleton().getExtensionFromMimeType(type)?.let { "$n.$it" } ?: n
        }
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, type)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return@withContext null
        runCatching {
            resolver.openOutputStream(uri)?.use { it.write(decoded.second) } ?: error("no stream")
            resolver.update(uri, ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }, null, null)
        }.onFailure { resolver.delete(uri, null, null); return@withContext null }
        name
    }

    /** `data:[mime][;base64],payload` → (mime, bytes). */
    fun decodeDataUrl(dataUrl: String): Pair<String, ByteArray>? {
        if (!dataUrl.startsWith("data:")) return null
        val comma = dataUrl.indexOf(',').takeIf { it > 0 } ?: return null
        val meta = dataUrl.substring(5, comma)
        val payload = dataUrl.substring(comma + 1)
        val mime = meta.substringBefore(';')
        val bytes = if (meta.endsWith(";base64")) runCatching { Base64.decode(payload, Base64.DEFAULT) }.getOrNull() ?: return null
        else Uri.decode(payload).toByteArray(Charsets.UTF_8)
        return mime to bytes
    }

    fun fileName(url: String, contentDisposition: String?, mimeType: String?): String =
        sanitize(URLUtil.guessFileName(url, contentDisposition, mimeType))

    /** No path separators or control characters; at most 120 characters. */
    fun sanitize(name: String): String =
        name.replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_").trim().trimStart('.').take(120)
}
