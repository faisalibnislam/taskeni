package app.taskeni.android.feature.settings

import app.taskeni.android.data.ApiProvider
import app.taskeni.android.data.AppRefresher
import app.taskeni.android.data.AppScope
import app.taskeni.android.data.InboxRepository
import app.taskeni.android.data.SnapshotCache
import app.taskeni.android.data.SyncOp
import app.taskeni.android.data.TaskeniApi
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.feature.signin.DeviceNames
import app.taskeni.android.network.ApiException
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.network.json
import app.taskeni.android.session.ConvexSession
import app.taskeni.android.session.NativeAuth
import app.taskeni.android.session.SessionState
import app.taskeni.android.session.SessionStore
import app.taskeni.android.shell.DevicePrefs
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import javax.inject.Inject
import javax.inject.Singleton

/**
 * What Settings needs from the rest of the app. [DefaultAccountEnv] wires the real pieces; tests pass
 * a fake with [app.taskeni.android.data.DemoApi].
 */
interface AccountEnv {
    val api: TaskeniApi
    val session: StateFlow<SessionState>
    val unread: Flow<Int>
    val deviceAppearance: Flow<Appearance>
    /** Work that must finish even if the page closes (saving on leave). */
    val scope: CoroutineScope

    suspend fun deviceId(): String
    /** Stores a new device token and starts over on it: new Convex session, empty cache. */
    suspend fun relink(token: String, workspaceId: String, workspaceName: String, userId: String?, userName: String?)
    /** Reloads Home, My work, Inbox and Boards. */
    suspend fun refreshAll()
    suspend fun setUserName(userId: String, name: String)
    suspend fun markAllRead()
    suspend fun setServer(server: ServerConfig)
}

@Singleton
class DefaultAccountEnv @Inject constructor(
    private val apis: ApiProvider,
    private val store: SessionStore,
    private val convex: ConvexSession,
    private val cache: SnapshotCache,
    private val refresher: AppRefresher,
    private val inbox: InboxRepository,
    prefs: DevicePrefs,
    appScope: AppScope,
) : AccountEnv {
    override val api: TaskeniApi get() = apis.api
    override val session: StateFlow<SessionState> = store.state
    override val unread: Flow<Int> = inbox.unread
    override val deviceAppearance: Flow<Appearance> = prefs.appearance
    override val scope: CoroutineScope = appScope

    override suspend fun deviceId() = store.deviceId()

    override suspend fun relink(token: String, workspaceId: String, workspaceName: String, userId: String?, userName: String?) {
        store.link(token, workspaceId, workspaceName, userId, userName)
        convex.reset(dropRefresh = true)
        runCatching { cache.clear() }
    }

    override suspend fun refreshAll() {
        refresher.refreshAll(force = true)
    }

    override suspend fun setUserName(userId: String, name: String) = store.setUser(userId, name)

    override suspend fun markAllRead() {
        inbox.markAllRead()
    }

    override suspend fun setServer(server: ServerConfig) = store.setServer(server)
}

@Module
@InstallIn(SingletonComponent::class)
abstract class SettingsModule {
    @Binds abstract fun accountEnv(impl: DefaultAccountEnv): AccountEnv
}

/**
 * The signed-in account for Settings (AccountStore.swift): read from `app:bootstrap`, written through
 * `sync:apply` and the `account:*` functions. Shared by every Settings page.
 */
@Singleton
class SettingsRepository @Inject constructor(val env: AccountEnv) {
    private val _account = MutableStateFlow<Loaded?>(null)
    private val mutex = Mutex()

    /** The account, tagged with the session it was read for (so a switch or sign-out never shows stale data). */
    data class Loaded(val key: String, val account: AccountSnapshot)

    val loaded: StateFlow<Loaded?> = _account.asStateFlow()

    private val demo: Boolean get() = env.session.value.demo

    fun current(): AccountSnapshot? = _account.value?.takeIf { it.key == env.session.value.accountKey }?.account

    /** Reads the account once per session, or again when [force]d (pull to refresh). */
    suspend fun load(force: Boolean = false) = mutex.withLock {
        val key = env.session.value.accountKey
        if (!force && _account.value?.key == key) return@withLock
        if (demo) SettingsDemo.register()
        val boot = env.api.query("app:bootstrap")
        val parsed = AccountParser.parse(boot) ?: throw ApiException.SignedOut()
        _account.value = Loaded(key, parsed)
    }

    private fun edit(transform: (AccountSnapshot) -> AccountSnapshot) {
        _account.update { l -> l?.copy(account = transform(l.account)) }
    }

    private suspend fun apply(ops: List<SyncOp>) {
        env.api.apply(ops)
        if (demo) SettingsDemo.apply(ops)
    }

    // ---- Profile ----

    suspend fun saveProfile(name: String, title: String) {
        val me = current()?.me ?: return
        val n = name.trim()
        if (n.isEmpty()) throw ApiException.Rejected("Your name can't be empty.")
        val t = title.trim()
        if (n == me.name && t == me.title.orEmpty()) return
        apply(listOf(SyncOp("users", me.id, mapOf("name" to n, "title" to t))))
        edit { it.copy(me = it.me.copy(name = n, title = t.ifEmpty { null })) }
        env.setUserName(me.id, n)
    }

    // ---- Preferences (shared with the web app) ----

    /** Prefs are written whole: the merged object, like the web app. Rolls back on failure. */
    suspend fun setPref(key: String, value: JsonElement) {
        val account = current() ?: return
        val before = account.prefs
        val next = JsonObject(before + (key to value))
        edit { it.copy(prefs = next) }
        try {
            apply(listOf(SyncOp("users", account.me.id, mapOf("prefs" to next))))
        } catch (e: Exception) {
            edit { it.copy(prefs = before) }
            throw e
        }
    }

    suspend fun setAppearance(appearance: Appearance) = setPref("theme", JsonPrimitive(appearance.wire))

    suspend fun setNotify(key: String, on: Boolean) {
        val notify = (current()?.prefs?.get("notify") as? JsonObject) ?: JsonObject(emptyMap())
        setPref("notify", JsonObject(notify + (key to JsonPrimitive(on))))
    }

    // ---- Workspaces ----

    /**
     * Links this device to another workspace (AccountStore.swift `switchWorkspace`): a new device token
     * for it (the old one is revoked), a fresh Convex session and cache, then everything reloads.
     * Returns the workspace's name.
     */
    suspend fun switchWorkspace(workspace: WorkspaceInfo): String {
        val account = current() ?: throw ApiException.SignedOut()
        val (token, name) = if (demo) {
            "tk_demo" to workspace.name
        } else {
            val r = env.api.mutation(
                "devices:link",
                json(
                    "wsId" to workspace.id, "deviceId" to env.deviceId(),
                    "deviceName" to DeviceNames.friendly(), "platform" to NativeAuth.LINK_PLATFORM,
                ),
            ) as? JsonObject
            val t = (r?.get("token") as? JsonPrimitive)?.contentOrNull ?: throw ApiException.Server()
            t to ((r["workspaceName"] as? JsonPrimitive)?.contentOrNull?.ifBlank { null } ?: workspace.name)
        }
        env.relink(token, workspace.id, name, account.me.id, account.me.name)
        // The server remembers where this account was last (best effort, on the new session).
        runCatching { apply(listOf(SyncOp("users", account.me.id, mapOf("currentWorkspaceId" to workspace.id)))) }
        runCatching { load(force = true) }
        env.refreshAll()
        return name
    }

    // ---- Security ----

    suspend fun changePassword(current: String, next: String) {
        env.api.action("account:changePassword", json("current" to current, "next" to next))
    }

    suspend fun signOutOtherSessions() {
        env.api.action("account:signOutOtherSessions")
    }
}
