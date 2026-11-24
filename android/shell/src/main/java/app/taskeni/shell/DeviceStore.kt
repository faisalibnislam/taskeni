package app.taskeni.shell

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.core.content.edit
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * What the shell keeps outside the web view: this device's id and name, the device token the web app
 * minted with `devices.link` (sealed with an Android Keystore key that never leaves the device), the
 * running timer and the unread count. Widgets, the share target, shortcuts and push use the token to
 * call the REST API without the web view. `shell.xml` is left out of backups (data_extraction_rules).
 */
class DeviceStore(context: Context) {
    private val app = context.applicationContext
    private val prefs: SharedPreferences = app.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    val deviceId: String
        get() = prefs.getString(K_DEVICE, null) ?: UUID.randomUUID().toString().also { prefs.edit { putString(K_DEVICE, it) } }

    val deviceName: String
        get() = Settings.Global.getString(app.contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() }
            ?: listOf(Build.MANUFACTURER.replaceFirstChar { it.uppercase() }, Build.MODEL).distinct().joinToString(" ")

    data class Link(val token: String, val apiBase: String, val workspaceId: String?, val workspaceName: String, val userName: String)

    var link: Link?
        get() {
            val sealed = prefs.getString(K_TOKEN, null) ?: return null
            val token = runCatching { open(sealed) }.getOrNull() ?: return null
            val api = prefs.getString(K_API, null) ?: return null
            return Link(token, api, prefs.getString(K_WS, null), prefs.getString(K_WS_NAME, "").orEmpty(), prefs.getString(K_USER, "").orEmpty())
        }
        set(value) = prefs.edit {
            if (value == null) {
                listOf(K_TOKEN, K_API, K_WS, K_WS_NAME, K_USER, K_TIMER_KEY, K_TIMER_TITLE, K_TIMER_BOARD, K_TIMER_AT, K_BADGE, K_PUSH_SENT).forEach { remove(it) }
            } else {
                putString(K_TOKEN, seal(value.token))
                putString(K_API, value.apiBase)
                putString(K_WS, value.workspaceId)
                putString(K_WS_NAME, value.workspaceName)
                putString(K_USER, value.userName)
            }
        }

    val linkedWorkspaceId: String? get() = if (prefs.contains(K_TOKEN)) prefs.getString(K_WS, null) else null

    data class Timer(val taskKey: String, val taskTitle: String, val boardName: String, val startedAt: Long)

    var timer: Timer?
        get() {
            val key = prefs.getString(K_TIMER_KEY, null) ?: return null
            return Timer(key, prefs.getString(K_TIMER_TITLE, "").orEmpty(), prefs.getString(K_TIMER_BOARD, "").orEmpty(), prefs.getLong(K_TIMER_AT, 0))
        }
        set(value) = prefs.edit {
            if (value == null) listOf(K_TIMER_KEY, K_TIMER_TITLE, K_TIMER_BOARD, K_TIMER_AT).forEach { remove(it) }
            else { putString(K_TIMER_KEY, value.taskKey); putString(K_TIMER_TITLE, value.taskTitle); putString(K_TIMER_BOARD, value.boardName); putLong(K_TIMER_AT, value.startedAt) }
        }

    var badge: Int
        get() = prefs.getInt(K_BADGE, 0)
        set(value) = prefs.edit { putInt(K_BADGE, value) }

    /** The FCM token last registered with the server (so it isn't sent on every launch). */
    var pushRegistered: String?
        get() = prefs.getString(K_PUSH_SENT, null)
        set(value) = prefs.edit { if (value == null) remove(K_PUSH_SENT) else putString(K_PUSH_SENT, value) }

    /** Asked for the notification permission once already (Android shows its dialog only twice). */
    var askedNotifications: Boolean
        get() = prefs.getBoolean(K_ASKED_NOTIF, false)
        set(value) = prefs.edit { putBoolean(K_ASKED_NOTIF, value) }

    // ── Keystore sealing (AES-256-GCM, key bound to this device) ──

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return gen.generateKey()
    }

    private fun seal(plain: String): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        val out = c.iv + c.doFinal(plain.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(out, Base64.NO_WRAP)
    }

    private fun open(sealed: String): String {
        val all = Base64.decode(sealed, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, all, 0, 12)) }
        return String(c.doFinal(all, 12, all.size - 12), Charsets.UTF_8)
    }

    companion object {
        const val FILE = "shell"
        private const val KEY_ALIAS = "taskeni-shell-token"
        private const val K_DEVICE = "deviceId"
        private const val K_TOKEN = "token"
        private const val K_API = "apiBase"
        private const val K_WS = "workspaceId"
        private const val K_WS_NAME = "workspaceName"
        private const val K_USER = "userName"
        private const val K_TIMER_KEY = "timerKey"
        private const val K_TIMER_TITLE = "timerTitle"
        private const val K_TIMER_BOARD = "timerBoard"
        private const val K_TIMER_AT = "timerAt"
        private const val K_BADGE = "badge"
        private const val K_PUSH_SENT = "pushRegistered"
        private const val K_ASKED_NOTIF = "askedNotifications"
    }
}
