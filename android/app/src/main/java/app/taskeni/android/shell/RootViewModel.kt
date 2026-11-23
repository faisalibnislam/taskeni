package app.taskeni.android.shell

import android.content.Context
import android.content.Intent
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.BuildConfig
import app.taskeni.android.data.AppRefresher
import app.taskeni.android.data.ApiProvider
import app.taskeni.android.data.Connectivity
import app.taskeni.android.data.DemoApi
import app.taskeni.android.data.InboxRepository
import app.taskeni.android.data.OfflineQueue
import app.taskeni.android.data.SnapshotCache
import app.taskeni.android.data.UserMessages
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.session.ConvexSession
import app.taskeni.android.session.SessionState
import app.taskeni.android.session.SessionStore
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import javax.inject.Inject
import javax.inject.Singleton

private val Context.prefsStore: DataStore<Preferences> by preferencesDataStore(name = "prefs")

/** Device preferences: the appearance is applied at launch, before the account's copy loads. */
@Singleton
class DevicePrefs @Inject constructor(@ApplicationContext private val context: Context) {
    private val appearanceKey = stringPreferencesKey("appearance")
    val appearance = context.prefsStore.data.map { Appearance.of(it[appearanceKey]) }
    suspend fun setAppearance(value: Appearance) {
        context.prefsStore.edit { it[appearanceKey] = value.wire }
    }
}

/** A request from outside the app: a deep link, a notification or a launch section (Debug). */
sealed interface LaunchRequest {
    data class Path(val path: String) : LaunchRequest
    data class Section(val name: String) : LaunchRequest
    data class QuickAdd(val text: String? = null) : LaunchRequest
}

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class RootViewModel @Inject constructor(
    private val store: SessionStore,
    private val convex: ConvexSession,
    private val prefs: DevicePrefs,
    private val refresher: AppRefresher,
    private val cache: SnapshotCache,
    private val demo: DemoApi,
    private val apis: ApiProvider,
    queue: OfflineQueue,
    connectivity: Connectivity,
    inbox: InboxRepository,
    home: app.taskeni.android.data.HomeRepository,
    val messages: UserMessages,
    private val oauth: app.taskeni.android.session.OAuthCallbacks,
) : ViewModel() {
    val session: StateFlow<SessionState> = store.state
    val appearance: StateFlow<Appearance> = prefs.appearance.stateIn(viewModelScope, SharingStarted.Eagerly, Appearance.System)
    val online: StateFlow<Boolean> = connectivity.online
    val me: StateFlow<app.taskeni.android.model.Person?> = home.home.map { it?.me }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)
    val unread: StateFlow<Int> = inbox.unread.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 0)
    val pending: StateFlow<Int> = queue.pending
        .map { list -> list.count { it.failure == null } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 0)

    private val _launch = MutableStateFlow<LaunchRequest?>(null)
    val launch: StateFlow<LaunchRequest?> = _launch.asStateFlow()

    init {
        viewModelScope.launch { store.load() }
        viewModelScope.launch {
            refresher.signedOut.filter { it }.collect {
                messages.show("You were signed out. Sign in again to continue.")
                signOut(revoke = false)
                refresher.clearSignedOut()
            }
        }
    }

    /** Reads the launching intent: deep links, notification paths and Debug launch options. */
    fun handle(intent: Intent?) {
        intent ?: return
        val demoRequested = BuildConfig.DEMO_ALLOWED && intent.getBooleanExtra("demo", false)
        viewModelScope.launch {
            if (demoRequested) {
                store.load()
                demo.reset()
                store.startDemo()
                cache.clear()
                refresher.refreshAll(force = true)
            }
            intent.getStringExtra("section")?.let { if (BuildConfig.DEMO_ALLOWED) _launch.value = LaunchRequest.Section(it) }
            intent.getStringExtra("path")?.let { _launch.value = LaunchRequest.Path(it) }
            intent.data?.let { uri ->
                when {
                    uri.scheme == "taskeni" && (uri.host == "auth-callback" || uri.host == "integration-done") -> oauth.deliver(uri)
                    uri.scheme == "taskeni" && uri.host == "add" -> _launch.value = LaunchRequest.QuickAdd(uri.getQueryParameter("title"))
                    uri.scheme == "taskeni" && uri.host == "task" -> uri.lastPathSegment?.let { _launch.value = LaunchRequest.Path("/t/$it") }
                    uri.scheme == "https" -> _launch.value = LaunchRequest.Path(uri.path ?: "/")
                }
            }
            if (intent.action == Intent.ACTION_SEND) {
                _launch.value = LaunchRequest.QuickAdd(intent.getStringExtra(Intent.EXTRA_TEXT))
            }
        }
    }

    fun consumeLaunch() { _launch.value = null }

    fun setAppearance(value: Appearance) = viewModelScope.launch { prefs.setAppearance(value) }

    /** Signs out: revokes the device token (best effort), clears this account's cache and the session. */
    fun signOut(revoke: Boolean = true) = viewModelScope.launch {
        if (revoke && !store.state.value.demo) runCatching { apis.api.revokeToken() }
        runCatching { cache.clear() }
        convex.reset(dropRefresh = true)
        store.signOut()
    }

    suspend fun awaitLoaded() = store.state.first { it.loaded }
}
