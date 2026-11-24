package app.taskeni.android.feature.signin

import android.net.Uri
import androidx.compose.runtime.Immutable
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.userText
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.session.OAuthCallbacks
import app.taskeni.android.session.SignInStage
import app.taskeni.android.session.WorkspaceChoice
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import javax.inject.Inject

/** The email page's modes (SignInEmailSheet.swift `Mode`). */
enum class EmailMode { SignIn, SignUp, Forgot, ResetCode }

/** Where a sign-in stands (SignInFlow.swift `Step`). */
@Immutable
sealed interface SignInStep {
    data object Start : SignInStep
    data class SecondStep(val email: String) : SignInStep
    data class ChooseWorkspace(val workspaces: List<WorkspaceChoice>, val current: String?) : SignInStep
    data class CreateWorkspace(val name: String) : SignInStep
    data object Finishing : SignInStep
}

@Immutable
data class SignInUiState(
    val step: SignInStep = SignInStep.Start,
    val busy: Boolean = false,
    /** "google" or "apple" while its browser page is open. */
    val provider: String? = null,
    val error: String? = null,
    /** The email page, when it's open. */
    val emailMode: EmailMode? = null,
    /** "Server: Local (10.0.2.2)" when not on Production. */
    val serverNote: String? = null,
    /** Debug builds: "Try sample data". */
    val showDemo: Boolean = false,
) {
    /** The two-step code, choosing or creating the workspace. */
    val needsMoreSteps: Boolean
        get() = step is SignInStep.SecondStep || step is SignInStep.ChooseWorkspace || step is SignInStep.CreateWorkspace

    /** "Signing you in" over the page. */
    val overlay: Boolean get() = provider != null || step == SignInStep.Finishing
}

/** The email page's rules (SignInEmailSheet.swift `canSubmit`, `strong`). */
object SignInRules {
    fun emailOk(email: String) = email.contains("@") && email.contains(".")

    /** 8 or more characters, with a letter and a digit. */
    fun strong(password: String) = password.length >= 8 && password.any { it.isLetter() } && password.any { it.isDigit() }

    fun canSubmit(mode: EmailMode, name: String, email: String, password: String, code: String, busy: Boolean = false): Boolean {
        if (busy) return false
        return when (mode) {
            EmailMode.SignIn -> emailOk(email) && password.isNotEmpty()
            EmailMode.SignUp -> emailOk(email) && strong(password) && name.isNotBlank()
            EmailMode.Forgot -> emailOk(email)
            EmailMode.ResetCode -> code.trim().length >= 6 && strong(password)
        }
    }

    /** The second step's code auto-submits once six digits are typed. */
    fun autoSubmitsCode(code: String) = code.length == 6 && code.all { it.isDigit() }

    fun firstName(name: String): String? = name.trim().split(Regex("\\s+")).firstOrNull()?.takeIf { it.isNotEmpty() }

    /** "Priya's team" for the first workspace. */
    fun suggestedWorkspace(name: String): String = firstName(name)?.let { "$it's team" } ?: ""

    fun serverNote(server: ServerConfig): String? {
        if (server.mode == ServerConfig.Mode.Production) return null
        val host = runCatching { Uri.parse(server.appUrl).host }.getOrNull() ?: server.appUrl.substringAfter("://").substringBefore('/')
        return "Server: ${server.label} ($host)"
    }
}

/**
 * Signing in, natively (SignInFlow.swift): email and password, Google and Apple through the browser,
 * the two-step code, then choosing or creating the workspace this device opens on. Linking the device
 * stores its token; the shell then shows the app.
 */
@HiltViewModel
class SignInViewModel @Inject constructor(
    private val handle: SavedStateHandle,
    private val backend: SignInBackend,
    private val callbacks: OAuthCallbacks,
) : ViewModel() {

    private val _state = MutableStateFlow(
        SignInUiState(
            serverNote = SignInRules.serverNote(backend.server),
            showDemo = isDebug,
            // A browser sign-in that was open when the process was stopped carries on.
            provider = handle.get<String>(KEY_PROVIDER),
            busy = handle.get<String>(KEY_PROVIDER) != null,
        ),
    )
    val state: StateFlow<SignInUiState> = _state.asStateFlow()

    private val _openUrl = Channel<String>(Channel.BUFFERED)
    /** Addresses to open in a Custom Tab (Google, Apple). */
    val openUrl: Flow<String> = _openUrl.receiveAsFlow()

    /** The sign-in session (Convex Auth JWT); it ends once the device is linked. Never saved. */
    private var jwt: String? = null
    private var userId: String? = null
    private var userName: String? = null
    private var browserOpenedAt = 0L
    private var browserCheck: Job? = null

    init {
        viewModelScope.launch {
            callbacks.latest.filterNotNull().collect { onCallback(it) }
        }
    }

    // ---- The email page ----

    fun openEmail(mode: EmailMode) {
        if (_state.value.busy) return
        _state.update { it.copy(emailMode = mode, error = null) }
    }

    fun setMode(mode: EmailMode) = _state.update { it.copy(emailMode = mode, error = null) }

    /** Cancel on the email page: back to the welcome page. */
    fun closeEmail() {
        jwt = null
        _state.update { it.copy(emailMode = null, step = SignInStep.Start, busy = false, error = null) }
    }

    fun dismissError() = _state.update { it.copy(error = null) }

    fun signIn(email: String, password: String) = launchAuth { backend.signIn(email.trim(), password).token }

    fun signUp(name: String, email: String, password: String) = launchAuth { backend.signUp(name.trim(), email.trim(), password).token }

    /** Emails the 8-digit code; the page then asks for it. */
    fun requestReset(email: String) {
        if (_state.value.busy) return
        viewModelScope.launch {
            _state.update { it.copy(busy = true, error = null) }
            try {
                backend.requestReset(email.trim())
                _state.update { it.copy(busy = false, emailMode = EmailMode.ResetCode) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                _state.update { it.copy(busy = false, error = e.userText()) }
            }
        }
    }

    fun reset(email: String, code: String, newPassword: String) = launchAuth { backend.reset(email.trim(), code.trim(), newPassword).token }

    // ---- Google and Apple ----

    fun oauth(provider: String) {
        if (_state.value.busy) return
        viewModelScope.launch {
            _state.update { it.copy(provider = provider, busy = true, error = null) }
            try {
                val start = backend.oauthStart(provider)
                handle[KEY_VERIFIER] = start.verifier
                handle[KEY_PROVIDER] = provider
                browserOpenedAt = System.currentTimeMillis()
                _openUrl.send(start.url)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                clearBrowser()
                _state.update { it.copy(provider = null, busy = false, error = e.userText()) }
            }
        }
    }

    /** The browser couldn't be opened at all. */
    fun browserFailed() {
        clearBrowser()
        _state.update { it.copy(provider = null, busy = false, error = "Couldn't open the browser to sign in. Install or turn on a browser and try again.") }
    }

    /**
     * The app is in front again. If the browser closed without coming back through
     * `taskeni://auth-callback`, the person cancelled: stop waiting (the callback, when there is one,
     * arrives within a moment of resuming).
     */
    fun onResumed() {
        if (handle.get<String>(KEY_VERIFIER) == null) return
        if (System.currentTimeMillis() - browserOpenedAt < 1_000) return
        browserCheck?.cancel()
        browserCheck = viewModelScope.launch {
            delay(1_500)
            if (handle.get<String>(KEY_VERIFIER) != null) cancelBrowser()
        }
    }

    /** "Cancel" on the overlay while the browser page is open. */
    fun cancelBrowser() {
        clearBrowser()
        _state.update { it.copy(provider = null, busy = false) }
    }

    private fun clearBrowser() {
        handle.remove<String>(KEY_VERIFIER)
        handle.remove<String>(KEY_PROVIDER)
    }

    private fun onCallback(uri: Uri) {
        if (uri.scheme != "taskeni" || uri.host != "auth-callback") return
        callbacks.consume()
        val verifier = handle.get<String>(KEY_VERIFIER) ?: return
        browserCheck?.cancel()
        clearBrowser()
        val code = uri.getQueryParameter("code")
        if (code.isNullOrBlank()) {
            _state.update { it.copy(provider = null, busy = false) }
            return
        }
        launchAuth(force = true) {
            val token = backend.oauthFinish(code, verifier).token
            _state.update { it.copy(provider = null) }
            token
        }
    }

    // ---- After signing in ----

    fun verify(code: String) {
        val token = jwt ?: return
        val c = code.trim()
        if (c.length < 6 || _state.value.busy) return
        launchStage { backend.verifySecondStep(token, c); backend.stage(token) }
    }

    fun choose(workspace: WorkspaceChoice) {
        if (_state.value.busy) return
        viewModelScope.launch { finish(workspace.id, workspace.name) }
    }

    fun createWorkspace(name: String, timezone: String = DeviceNames.timezone()) {
        val token = jwt ?: return
        if (_state.value.busy) return
        val n = name.trim()
        if (n.isEmpty()) {
            _state.update { it.copy(error = "Give the workspace a name.") }
            return
        }
        viewModelScope.launch {
            _state.update { it.copy(busy = true, error = null) }
            try {
                val id = backend.createWorkspace(token, n, timezone)
                _state.update { it.copy(busy = false) }
                finish(id, n)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                _state.update { it.copy(busy = false, error = e.userText()) }
            }
        }
    }

    /** Cancel on a step after signing in: back to the start. */
    fun cancelSteps() {
        jwt = null
        _state.update { it.copy(step = SignInStep.Start, busy = false, provider = null, error = null) }
    }

    /** Debug builds: the sample workspace. */
    fun tryDemo() {
        viewModelScope.launch { backend.startDemo() }
    }

    // ---- Internals ----

    private fun launchAuth(force: Boolean = false, work: suspend () -> String) {
        if (_state.value.busy && !force) return
        launchStage {
            val token = work()
            jwt = token
            backend.stage(token)
        }
    }

    private fun launchStage(work: suspend () -> SignInStage) {
        viewModelScope.launch {
            _state.update { it.copy(busy = true, error = null) }
            val stage = try {
                work()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                _state.update { it.copy(busy = false, provider = null, error = e.userText()) }
                return@launch
            }
            _state.update { it.copy(busy = false, provider = null) }
            advance(stage)
        }
    }

    private suspend fun advance(stage: SignInStage) {
        when (stage) {
            is SignInStage.SecondStep -> _state.update { it.copy(step = SignInStep.SecondStep(stage.email)) }
            is SignInStage.Ready -> {
                userId = stage.userId
                userName = stage.name.ifBlank { null }
                val list = stage.workspaces
                val pick = list.firstOrNull { it.id == stage.currentWorkspaceId } ?: list.singleOrNull()
                when {
                    list.isEmpty() -> _state.update { it.copy(step = SignInStep.CreateWorkspace(stage.name)) }
                    pick != null -> finish(pick.id, pick.name)
                    else -> _state.update { it.copy(step = SignInStep.ChooseWorkspace(list, stage.currentWorkspaceId)) }
                }
            }
        }
    }

    private suspend fun finish(workspaceId: String, name: String) {
        val token = jwt ?: return
        _state.update { it.copy(step = SignInStep.Finishing, busy = true, error = null) }
        try {
            val linked = backend.link(token, workspaceId)
            backend.saveLink(linked.token, workspaceId, linked.workspaceName.ifEmpty { name }, userId, userName)
            jwt = null
            // Back to a fresh welcome page for the next time someone signs out.
            _state.update { SignInUiState(serverNote = it.serverNote, showDemo = it.showDemo) }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            _state.update { it.copy(step = SignInStep.Start, busy = false, error = e.userText()) }
        }
    }

    private companion object {
        const val KEY_VERIFIER = "signin.verifier"
        const val KEY_PROVIDER = "signin.provider"
        val isDebug: Boolean = app.taskeni.android.BuildConfig.DEBUG
    }
}
