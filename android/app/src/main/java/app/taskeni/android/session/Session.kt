package app.taskeni.android.session

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import app.taskeni.android.network.ServerConfig
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

private val Context.sessionStore: DataStore<Preferences> by preferencesDataStore(name = "session")

/** What the app knows about who is signed in, where. */
data class SessionState(
    val loaded: Boolean = false,
    val server: ServerConfig = ServerConfig.Production,
    /** The device token `tk_…` (REST). */
    val token: String? = null,
    val workspaceId: String? = null,
    val workspaceName: String? = null,
    val userId: String? = null,
    val userName: String? = null,
    /** Sample data on the device, no account (Debug and screenshots). Never persisted. */
    val demo: Boolean = false,
) {
    val isLinked: Boolean get() = demo || token != null

    /** Separates caches between accounts and servers. */
    val accountKey: String get() = if (demo) "demo" else "${server.apiUrl}|${workspaceId ?: "-"}|${token?.takeLast(8) ?: "-"}"
}

@Serializable
private data class Secrets(
    val token: String? = null,
    val convexRefreshToken: String? = null,
)

@Serializable
private data class Stored(
    val serverMode: String = "Production",
    val customApi: String? = null,
    val customApp: String? = null,
    val workspaceId: String? = null,
    val workspaceName: String? = null,
    val userId: String? = null,
    val userName: String? = null,
)

/**
 * Persists the session. Secrets (the device token and the Convex refresh token) are encrypted with an
 * AES-GCM key held in the Android Keystore (never exportable); everything else is plain DataStore.
 *
 * Keystore calls (key creation, AES-GCM) are binder calls that can take hundreds of milliseconds on a
 * cold start, so every read and write runs on [io], never on the caller's (often main) thread.
 * The session file is excluded from backups (`res/xml/data_extraction_rules.xml`): a restored copy
 * couldn't be decrypted on another device anyway.
 */
class SessionStore(private val context: Context, private val io: CoroutineDispatcher = Dispatchers.IO) {
    private val json = Json { ignoreUnknownKeys = true; explicitNulls = false }
    private val _state = MutableStateFlow(SessionState())
    val state: StateFlow<SessionState> = _state.asStateFlow()

    @Volatile private var refreshToken: String? = null

    private object Keys {
        val stored = stringPreferencesKey("stored")
        val secrets = stringPreferencesKey("secrets")
        val deviceId = stringPreferencesKey("device_id")
    }

    private val loadLock = kotlinx.coroutines.sync.Mutex()

    suspend fun load() = loadLock.withLock {
        if (_state.value.loaded) return@withLock
        val (stored, secrets) = withContext(io) {
            val prefs = context.sessionStore.data.first()
            val stored = prefs[Keys.stored]?.let { runCatching { json.decodeFromString<Stored>(it) }.getOrNull() } ?: Stored()
            val secrets = prefs[Keys.secrets]?.let { decrypt(it) }?.let { runCatching { json.decodeFromString<Secrets>(it) }.getOrNull() } ?: Secrets()
            stored to secrets
        }
        refreshToken = secrets.convexRefreshToken
        _state.value = SessionState(
            loaded = true,
            server = serverOf(stored),
            token = secrets.token,
            workspaceId = stored.workspaceId,
            workspaceName = stored.workspaceName,
            userId = stored.userId,
            userName = stored.userName,
        )
    }

    /** Starts the in-memory demo session (nothing is written). */
    suspend fun startDemo() = loadLock.withLock {
        _state.value = SessionState(loaded = true, demo = true, workspaceId = "ws_demo", workspaceName = "Taskeni Team", userId = "u_priya", userName = "Priya Shah")
    }

    suspend fun deviceId(): String = withContext(io) {
        val existing = context.sessionStore.data.first()[Keys.deviceId]
        if (existing != null) return@withContext existing
        val id = UUID.randomUUID().toString()
        context.sessionStore.edit { it[Keys.deviceId] = id }
        id
    }

    suspend fun link(token: String, workspaceId: String, workspaceName: String, userId: String?, userName: String?) {
        refreshToken = null
        _state.update { it.copy(token = token, workspaceId = workspaceId, workspaceName = workspaceName, userId = userId, userName = userName) }
        persist()
    }

    suspend fun setUser(userId: String?, userName: String?) {
        _state.update { it.copy(userId = userId ?: it.userId, userName = userName ?: it.userName) }
        persist()
    }

    suspend fun setServer(server: ServerConfig) {
        _state.update { it.copy(server = server) }
        persist()
    }

    fun convexRefreshToken(): String? = refreshToken

    suspend fun setConvexRefreshToken(value: String?) {
        if (refreshToken == value) return
        refreshToken = value
        if (!_state.value.demo) persist()
    }

    suspend fun signOut() {
        refreshToken = null
        _state.update { SessionState(loaded = true, server = it.server) }
        persist()
    }

    private suspend fun persist() {
        val s = _state.value
        if (s.demo) return
        val stored = Stored(
            serverMode = s.server.mode.name,
            customApi = if (s.server.mode == ServerConfig.Mode.Custom) s.server.apiUrl else null,
            customApp = if (s.server.mode == ServerConfig.Mode.Custom) s.server.appUrl else null,
            workspaceId = s.workspaceId, workspaceName = s.workspaceName, userId = s.userId, userName = s.userName,
        )
        val secrets = json.encodeToString(Secrets.serializer(), Secrets(s.token, refreshToken))
        withContext(io) {
            val sealed = encrypt(secrets)
            context.sessionStore.edit {
                it[Keys.stored] = json.encodeToString(Stored.serializer(), stored)
                it[Keys.secrets] = sealed
            }
        }
    }

    private fun serverOf(s: Stored): ServerConfig = when (s.serverMode) {
        "Local" -> ServerConfig.Local
        "Custom" -> if (s.customApi != null && s.customApp != null) runCatching { ServerConfig.custom(s.customApi, s.customApp) }.getOrDefault(ServerConfig.Production) else ServerConfig.Production
        else -> ServerConfig.Production
    }

    // ---- Keystore ----

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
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

    private fun encrypt(plain: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        val out = cipher.iv + cipher.doFinal(plain.toByteArray())
        return Base64.encodeToString(out, Base64.NO_WRAP)
    }

    private fun decrypt(encoded: String): String? = runCatching {
        val bytes = Base64.decode(encoded, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, 12))
        String(cipher.doFinal(bytes, 12, bytes.size - 12))
    }.getOrNull()

    private companion object {
        const val KEY_ALIAS = "app.taskeni.session"
    }
}
