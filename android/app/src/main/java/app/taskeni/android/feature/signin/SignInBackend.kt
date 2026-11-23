package app.taskeni.android.feature.signin

import android.os.Build
import app.taskeni.android.data.AppRefresher
import app.taskeni.android.data.DemoApi
import app.taskeni.android.data.SnapshotCache
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.session.AuthTokens
import app.taskeni.android.session.NativeAuth
import app.taskeni.android.session.OAuthStart
import app.taskeni.android.session.SessionStore
import app.taskeni.android.session.SignInStage
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import java.time.ZoneId
import javax.inject.Inject
import javax.inject.Singleton

/** A device token minted for a workspace (`devices:link`). */
data class LinkedDevice(val token: String, val workspaceName: String)

/**
 * Everything the sign-in screen asks of the outside world. [DefaultSignInBackend] talks to Taskeni
 * through [NativeAuth] and stores the session; tests use a fake.
 */
interface SignInBackend {
    /** The server sign-in talks to (shown on the welcome page when it isn't Production). */
    val server: ServerConfig

    suspend fun signIn(email: String, password: String): AuthTokens
    suspend fun signUp(name: String, email: String, password: String): AuthTokens
    suspend fun requestReset(email: String)
    suspend fun reset(email: String, code: String, newPassword: String): AuthTokens
    suspend fun oauthStart(provider: String): OAuthStart
    suspend fun oauthFinish(code: String, verifier: String): AuthTokens
    suspend fun stage(jwt: String): SignInStage
    suspend fun verifySecondStep(jwt: String, code: String)
    suspend fun createWorkspace(jwt: String, name: String, timezone: String): String
    suspend fun link(jwt: String, workspaceId: String): LinkedDevice

    /** Stores the device token; the shell then switches to the app by itself. */
    suspend fun saveLink(token: String, workspaceId: String, workspaceName: String, userId: String?, userName: String?)

    /** Debug only: the sample workspace on the device, no account. */
    suspend fun startDemo()
}

@Singleton
class DefaultSignInBackend @Inject constructor(
    private val auth: NativeAuth,
    private val store: SessionStore,
    private val demo: DemoApi,
    private val cache: SnapshotCache,
    private val refresher: AppRefresher,
) : SignInBackend {
    override val server: ServerConfig get() = store.state.value.server

    override suspend fun signIn(email: String, password: String) = auth.signIn(email, password)
    override suspend fun signUp(name: String, email: String, password: String) = auth.signUp(name, email, password)
    override suspend fun requestReset(email: String) = auth.requestReset(email)
    override suspend fun reset(email: String, code: String, newPassword: String) = auth.reset(email, code, newPassword)
    override suspend fun oauthStart(provider: String) = auth.oauthStart(provider)
    override suspend fun oauthFinish(code: String, verifier: String) = auth.oauthFinish(code, verifier)
    override suspend fun stage(jwt: String) = auth.stage(jwt)
    override suspend fun verifySecondStep(jwt: String, code: String) = auth.verifySecondStep(jwt, code)
    override suspend fun createWorkspace(jwt: String, name: String, timezone: String) = auth.createWorkspace(jwt, name, timezone)

    override suspend fun link(jwt: String, workspaceId: String): LinkedDevice {
        val (token, name) = auth.link(jwt, workspaceId, store.deviceId(), DeviceNames.friendly())
        return LinkedDevice(token, name)
    }

    override suspend fun saveLink(token: String, workspaceId: String, workspaceName: String, userId: String?, userName: String?) {
        cache.clear()
        store.link(token, workspaceId, workspaceName, userId, userName)
    }

    override suspend fun startDemo() {
        demo.reset()
        store.startDemo()
        cache.clear()
        refresher.refreshAll(force = true)
    }
}

@Module
@InstallIn(SingletonComponent::class)
abstract class SignInModule {
    @Binds abstract fun signInBackend(impl: DefaultSignInBackend): SignInBackend
}

/** The name this device shows in the account's device list ("Pixel 10", "Galaxy Tab S10"). */
object DeviceNames {
    fun friendly(manufacturer: String = Build.MANUFACTURER.orEmpty(), model: String = Build.MODEL.orEmpty()): String {
        val m = model.trim()
        val maker = manufacturer.trim()
        val name = when {
            m.isEmpty() -> maker
            maker.isEmpty() || m.startsWith(maker, ignoreCase = true) -> m
            // Google's and Samsung's own names read better without the maker ("Pixel 10").
            maker.equals("Google", true) && m.startsWith("Pixel", true) -> m
            else -> "${maker.replaceFirstChar { it.uppercase() }} $m"
        }
        return name.ifBlank { "Android device" }.take(60)
    }

    fun timezone(): String = ZoneId.systemDefault().id
}
