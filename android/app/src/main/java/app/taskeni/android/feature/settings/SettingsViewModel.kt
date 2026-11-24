package app.taskeni.android.feature.settings

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.BuildConfig
import app.taskeni.android.data.UserMessages
import app.taskeni.android.data.userText
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.network.ApiException
import app.taskeni.android.network.ServerConfig
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.onStart
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import javax.inject.Inject

/** What's happening on a Settings page right now (spinners, dialogs). */
@Immutable
data class SettingsWork(
    val refreshing: Boolean = false,
    /** The workspace being switched to. */
    val switchingTo: String? = null,
    val savingPassword: Boolean = false,
    /** The password was changed: its page closes. */
    val passwordChanged: Boolean = false,
    /** An error worth an alert: title and message. */
    val error: Pair<String, String>? = null,
    val loadError: String? = null,
)

@Immutable
data class SettingsUiState(
    val account: AccountSnapshot? = null,
    val userName: String? = null,
    val workspaceId: String? = null,
    val workspaceName: String? = null,
    val demo: Boolean = false,
    val server: ServerConfig = ServerConfig.Production,
    val appearance: Appearance = Appearance.System,
    val unread: Int = 0,
    val version: String = "",
    val debug: Boolean = false,
    val work: SettingsWork = SettingsWork(),
) {
    val name: String get() = account?.me?.name?.ifBlank { null } ?: userName ?: "Not signed in"
    val email: String? get() = account?.email
    val role: String? get() = roleLabel(account?.role(workspaceId))
    val loading: Boolean get() = account == null && work.loadError == null
}

/**
 * Settings (SettingsView.swift and its pages). One view model per page entry; the account itself lives
 * in the shared [SettingsRepository], so every page sees the same copy.
 */
@HiltViewModel
class SettingsViewModel @Inject constructor(
    private val repo: SettingsRepository,
    private val messages: UserMessages,
) : ViewModel() {
    private val env get() = repo.env
    private val work = MutableStateFlow(SettingsWork())

    private val device = combine(env.deviceAppearance.onStart { emit(Appearance.System) }, env.unread.onStart { emit(0) }) { a, u -> a to u }

    val state: StateFlow<SettingsUiState> = combine(repo.loaded, env.session, device, work) { loaded, s, (appearance, unread), w ->
        SettingsUiState(
            account = loaded?.takeIf { it.key == s.accountKey }?.account,
            userName = s.userName,
            workspaceId = s.workspaceId,
            workspaceName = s.workspaceName,
            demo = s.demo,
            server = s.server,
            appearance = appearance,
            unread = unread,
            version = VERSION,
            debug = BuildConfig.DEBUG,
            work = w,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), SettingsUiState(version = VERSION, debug = BuildConfig.DEBUG))

    init {
        load(force = false)
    }

    fun refresh() = load(force = true)

    private fun load(force: Boolean) {
        viewModelScope.launch {
            work.update { it.copy(refreshing = force, loadError = null) }
            try {
                repo.load(force)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                work.update { it.copy(loadError = e.userText()) }
            } finally {
                work.update { it.copy(refreshing = false) }
            }
        }
    }

    fun dismissError() = work.update { it.copy(error = null) }

    private fun fail(title: String, e: Throwable) = work.update { it.copy(error = title to e.userText()) }

    // ---- Profile ----

    /** Saves the name and job title when they changed. Runs on the app scope, so leaving the page still saves. */
    fun saveProfile(name: String, title: String) {
        val me = repo.current()?.me ?: return
        if (name.trim() == me.name && title.trim() == me.title.orEmpty()) return
        if (name.isBlank()) return
        env.scope.launch {
            try {
                repo.saveProfile(name, title)
                messages.show("Saved")
                runCatching { env.refreshAll() }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                fail("Couldn't save the change", e)
            }
        }
    }

    // ---- Appearance ----

    /** The account's copy (the device's is set by the shell through `onAppearance`). */
    fun setAppearance(appearance: Appearance) {
        if (repo.current()?.theme == appearance) return
        viewModelScope.launch {
            try {
                repo.setAppearance(appearance)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                fail("Couldn't save the change", e)
            }
        }
    }

    // ---- Notifications ----

    fun setNotify(key: String, on: Boolean) {
        viewModelScope.launch {
            try {
                repo.setNotify(key, on)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                fail("Couldn't save the change", e)
            }
        }
    }

    fun markAllRead() {
        env.scope.launch {
            runCatching { env.markAllRead() }
                .onSuccess { messages.show("All notifications marked read") }
                .onFailure { if (it is ApiException) messages.error(it) }
        }
    }

    // ---- Workspaces ----

    fun switchWorkspace(workspace: WorkspaceInfo) {
        if (work.value.switchingTo != null || workspace.id == env.session.value.workspaceId) return
        work.update { it.copy(switchingTo = workspace.id) }
        env.scope.launch {
            try {
                val name = repo.switchWorkspace(workspace)
                messages.show("Now in $name")
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                fail("Couldn't switch workspace", e)
            } finally {
                work.update { it.copy(switchingTo = null) }
            }
        }
    }

    // ---- Security ----

    fun changePassword(current: String, next: String) {
        if (current.isEmpty() || next.length < 8 || work.value.savingPassword) return
        work.update { it.copy(savingPassword = true) }
        viewModelScope.launch {
            try {
                repo.changePassword(current, next)
                work.update { it.copy(passwordChanged = true) }
                messages.show("Password changed")
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                fail("Couldn't change the password", e)
            } finally {
                work.update { it.copy(savingPassword = false) }
            }
        }
    }

    fun signOutOtherSessions() {
        viewModelScope.launch {
            try {
                repo.signOutOtherSessions()
                messages.show("Signed out everywhere else")
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                fail("Couldn't sign out other sessions", e)
            }
        }
    }

    // ---- Advanced ----

    /** Points the app at another server. The caller signs out afterwards (the token belongs to the old one). */
    suspend fun setServer(server: ServerConfig) = env.setServer(server)

    companion object {
        val VERSION = "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})"
    }
}
