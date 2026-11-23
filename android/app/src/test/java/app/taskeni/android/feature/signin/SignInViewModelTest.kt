package app.taskeni.android.feature.signin

import android.net.Uri
import androidx.lifecycle.SavedStateHandle
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.network.ApiException
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.session.AuthTokens
import app.taskeni.android.session.OAuthCallbacks
import app.taskeni.android.session.OAuthStart
import app.taskeni.android.session.SignInStage
import app.taskeni.android.session.WorkspaceChoice
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** A backend that answers from a script and records what was asked. */
private class FakeBackend : SignInBackend {
    override var server: ServerConfig = ServerConfig.Production
    val calls = mutableListOf<String>()
    var stages = ArrayDeque<SignInStage>()
    var failSignIn: Exception? = null
    var saved: List<String?>? = null

    private fun tokens(tag: String): AuthTokens { calls += tag; return AuthTokens("jwt", "refresh") }

    override suspend fun signIn(email: String, password: String): AuthTokens {
        failSignIn?.let { throw it }
        return tokens("signIn:$email")
    }
    override suspend fun signUp(name: String, email: String, password: String) = tokens("signUp:$name:$email")
    override suspend fun requestReset(email: String) { calls += "requestReset:$email" }
    override suspend fun reset(email: String, code: String, newPassword: String) = tokens("reset:$email:$code")
    override suspend fun oauthStart(provider: String): OAuthStart { calls += "oauthStart:$provider"; return OAuthStart("https://app.taskeni.app/oauth/start?u=x", "verifier-1") }
    override suspend fun oauthFinish(code: String, verifier: String) = tokens("oauthFinish:$code:$verifier")
    override suspend fun stage(jwt: String): SignInStage { calls += "stage"; return stages.removeFirst() }
    override suspend fun verifySecondStep(jwt: String, code: String) { calls += "verify:$code" }
    override suspend fun createWorkspace(jwt: String, name: String, timezone: String): String { calls += "create:$name"; return "ws_new" }
    override suspend fun link(jwt: String, workspaceId: String): LinkedDevice { calls += "link:$workspaceId"; return LinkedDevice("tk_abc", "") }
    override suspend fun saveLink(token: String, workspaceId: String, workspaceName: String, userId: String?, userName: String?) {
        saved = listOf(token, workspaceId, workspaceName, userId, userName)
    }
    override suspend fun startDemo() { calls += "demo" }
}

private fun ready(vararg ws: WorkspaceChoice, current: String? = null, name: String = "Priya Shah") =
    SignInStage.Ready("u_priya", name, ws.toList(), current, onboarding = false)

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36])
class SignInViewModelTest {
    private val team = WorkspaceChoice("ws_team", "Taskeni Team", "T")
    private val side = WorkspaceChoice("ws_side", "Northlight Studio", "N")
    private lateinit var backend: FakeBackend
    private lateinit var callbacks: OAuthCallbacks

    @Before fun setUp() {
        Dispatchers.setMain(UnconfinedTestDispatcher())
        backend = FakeBackend()
        callbacks = OAuthCallbacks()
    }

    @After fun tearDown() = Dispatchers.resetMain()

    private fun vm(handle: SavedStateHandle = SavedStateHandle()) = SignInViewModel(handle, backend, callbacks)

    @Test fun emailSignInWithOneWorkspaceLinksStraightAway() = runTest {
        backend.stages += ready(team)
        val vm = vm()
        vm.openEmail(EmailMode.SignIn)
        vm.signIn(" priya@example.com ", "secret1")
        advanceUntilIdle()
        assertEquals(listOf("signIn:priya@example.com", "stage", "link:ws_team"), backend.calls)
        assertEquals(listOf("tk_abc", "ws_team", "Taskeni Team", "u_priya", "Priya Shah"), backend.saved)
        // Back to a fresh welcome page for next time.
        assertEquals(SignInStep.Start, vm.state.value.step)
        assertNull(vm.state.value.emailMode)
        assertFalse(vm.state.value.busy)
    }

    @Test fun theLastUsedWorkspaceWinsOverChoosing() = runTest {
        backend.stages += ready(team, side, current = "ws_side")
        val vm = vm()
        vm.signIn("priya@example.com", "secret1")
        advanceUntilIdle()
        assertEquals("link:ws_side", backend.calls.last())
    }

    @Test fun secondStepThenChoosingAWorkspace() = runTest {
        backend.stages += SignInStage.SecondStep("priya@example.com")
        backend.stages += ready(team, side)
        val vm = vm()
        vm.signIn("priya@example.com", "secret1")
        advanceUntilIdle()
        assertEquals(SignInStep.SecondStep("priya@example.com"), vm.state.value.step)
        assertTrue(vm.state.value.needsMoreSteps)

        vm.verify("12345") // too short: ignored
        vm.verify("123456")
        advanceUntilIdle()
        assertTrue(backend.calls.contains("verify:123456"))
        val step = vm.state.value.step as SignInStep.ChooseWorkspace
        assertEquals(listOf(team, side), step.workspaces)

        vm.choose(side)
        advanceUntilIdle()
        assertEquals("link:ws_side", backend.calls.last())
        assertEquals("Northlight Studio", backend.saved!![2])
    }

    @Test fun noWorkspaceAsksToCreateOne() = runTest {
        backend.stages += ready(name = "Priya Shah")
        val vm = vm()
        vm.signUp("Priya Shah", "priya@example.com", "secret12")
        advanceUntilIdle()
        assertEquals(SignInStep.CreateWorkspace("Priya Shah"), vm.state.value.step)

        vm.createWorkspace("   ")
        assertEquals("Give the workspace a name.", vm.state.value.error)

        vm.createWorkspace("Priya's team", "Europe/London")
        advanceUntilIdle()
        assertEquals(listOf("signUp:Priya Shah:priya@example.com", "stage", "create:Priya's team", "link:ws_new"), backend.calls)
        assertEquals("Priya's team", backend.saved!![2])
    }

    @Test fun aRejectedPasswordShowsTheServersWords() = runTest {
        backend.failSignIn = ApiException.Rejected("That email and password don't match. Check them and try again.")
        val vm = vm()
        vm.openEmail(EmailMode.SignIn)
        vm.signIn("priya@example.com", "nope")
        advanceUntilIdle()
        assertEquals("That email and password don't match. Check them and try again.", vm.state.value.error)
        assertEquals(EmailMode.SignIn, vm.state.value.emailMode)
        assertFalse(vm.state.value.busy)
    }

    @Test fun forgotPasswordMovesToTheCode() = runTest {
        val vm = vm()
        vm.openEmail(EmailMode.Forgot)
        vm.requestReset("priya@example.com")
        advanceUntilIdle()
        assertEquals(EmailMode.ResetCode, vm.state.value.emailMode)
        assertEquals("requestReset:priya@example.com", backend.calls.single())
    }

    @Test fun googleOpensTheBrowserAndFinishesOnTheCallback() = runTest {
        backend.stages += ready(team)
        val handle = SavedStateHandle()
        val vm = vm(handle)
        val opened = mutableListOf<String>()
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { vm.openUrl.collect { opened += it } }
        vm.oauth("google")
        advanceUntilIdle()
        assertEquals(listOf("https://app.taskeni.app/oauth/start?u=x"), opened)
        assertEquals("google", vm.state.value.provider)
        assertEquals("verifier-1", handle.get<String>("signin.verifier"))

        callbacks.deliver(Uri.parse("taskeni://auth-callback?path=%2Fsignin&code=abc"))
        advanceUntilIdle()
        assertTrue(backend.calls.contains("oauthFinish:abc:verifier-1"))
        assertEquals("link:ws_team", backend.calls.last())
        assertNull(callbacks.latest.value)
        assertNull(handle.get<String>("signin.verifier"))
        assertNull(vm.state.value.provider)
    }

    @Test fun aCallbackWithoutACodeCancelsQuietly() = runTest {
        val vm = vm()
        vm.oauth("apple")
        advanceUntilIdle()
        callbacks.deliver(Uri.parse("taskeni://auth-callback?path=%2Fsignin"))
        advanceUntilIdle()
        assertNull(vm.state.value.provider)
        assertFalse(vm.state.value.busy)
        assertNull(vm.state.value.error)
    }

    @Test fun theVerifierSurvivesProcessDeath() = runTest {
        backend.stages += ready(team)
        // The process was stopped while the browser was open: the restored handle still has the verifier.
        val handle = SavedStateHandle(mapOf("signin.verifier" to "saved-verifier", "signin.provider" to "google"))
        val vm = vm(handle)
        assertEquals("google", vm.state.value.provider)
        callbacks.deliver(Uri.parse("taskeni://auth-callback?code=xyz"))
        advanceUntilIdle()
        assertTrue(backend.calls.contains("oauthFinish:xyz:saved-verifier"))
    }

    @Test fun integrationCallbacksAreLeftForOthers() = runTest {
        vm()
        val uri = Uri.parse("taskeni://integration-done?kind=slack&result=connected")
        callbacks.deliver(uri)
        advanceUntilIdle()
        assertEquals(uri, callbacks.latest.value)
    }

    @Test fun rules() {
        assertTrue(SignInRules.strong("abcdefg1"))
        assertFalse(SignInRules.strong("abcdefgh"))
        assertFalse(SignInRules.strong("1234567a".take(7)))
        assertTrue(SignInRules.canSubmit(EmailMode.SignIn, "", "a@b.co", "x", ""))
        assertFalse(SignInRules.canSubmit(EmailMode.SignIn, "", "ab.co", "x", ""))
        assertFalse(SignInRules.canSubmit(EmailMode.SignUp, " ", "a@b.co", "abcdefg1", ""))
        assertTrue(SignInRules.canSubmit(EmailMode.ResetCode, "", "", "abcdefg1", "12345678"))
        assertFalse(SignInRules.canSubmit(EmailMode.Forgot, "", "a@b.co", "", "", busy = true))
        assertTrue(SignInRules.autoSubmitsCode("123456"))
        assertFalse(SignInRules.autoSubmitsCode("12345a"))
        assertEquals("Priya's team", SignInRules.suggestedWorkspace("Priya Shah"))
        assertEquals("", SignInRules.suggestedWorkspace("  "))
        assertNull(SignInRules.serverNote(ServerConfig.Production))
        assertEquals("Server: Local (10.0.2.2)", SignInRules.serverNote(ServerConfig.Local))
        assertEquals("Pixel 10", DeviceNames.friendly("Google", "Pixel 10"))
        assertEquals("Samsung SM-X910", DeviceNames.friendly("samsung", "SM-X910"))
        assertEquals("Galaxy Tab", DeviceNames.friendly("", "Galaxy Tab"))
    }
}
