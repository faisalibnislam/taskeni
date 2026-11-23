package app.taskeni.android.feature.settings

import app.taskeni.android.data.DemoApi
import app.taskeni.android.data.SyncOp
import app.taskeni.android.data.TaskeniApi
import app.taskeni.android.data.UserMessages
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.session.SessionState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Demo answers plus a record of every write and Convex call. */
private class RecordingApi(private val demo: DemoApi = DemoApi()) : TaskeniApi by demo {
    val applied = mutableListOf<SyncOp>()
    val calls = mutableListOf<String>()
    var failApply = false
    var linkReply: JsonElement = JsonObject(mapOf("token" to JsonPrimitive("tk_new"), "workspaceName" to JsonPrimitive("Northlight Studio")))

    override suspend fun apply(ops: List<SyncOp>) {
        if (failApply) throw app.taskeni.android.network.ApiException.Offline()
        applied += ops
    }
    override suspend fun mutation(function: String, args: JsonObject): JsonElement {
        calls += "$function ${args["wsId"]?.jsonPrimitive?.content.orEmpty()}".trim()
        return if (function == "devices:link") linkReply else kotlinx.serialization.json.JsonNull
    }
    override suspend fun action(function: String, args: JsonObject): JsonElement {
        calls += function
        return kotlinx.serialization.json.JsonNull
    }
}

private class FakeEnv(override val api: RecordingApi, override val scope: CoroutineScope, demo: Boolean = false) : AccountEnv {
    val state = MutableStateFlow(SessionState(loaded = true, token = "tk_old", workspaceId = "ws_demo", workspaceName = "Taskeni Team", userId = "u_priya", userName = "Priya Shah", demo = demo))
    override val session: StateFlow<SessionState> = state
    override val unread: Flow<Int> = flowOf(3)
    override val deviceAppearance: Flow<Appearance> = flowOf(Appearance.Dark)
    val log = mutableListOf<String>()

    override suspend fun deviceId() = "device-1234"
    override suspend fun relink(token: String, workspaceId: String, workspaceName: String, userId: String?, userName: String?) {
        log += "relink $token $workspaceId $workspaceName"
        state.update { it.copy(token = token, workspaceId = workspaceId, workspaceName = workspaceName) }
    }
    override suspend fun refreshAll() { log += "refreshAll" }
    override suspend fun setUserName(userId: String, name: String) { log += "name $name" }
    override suspend fun markAllRead() { log += "markAllRead" }
    override suspend fun setServer(server: ServerConfig) { log += "server ${server.label}" }
}

@OptIn(ExperimentalCoroutinesApi::class)
class SettingsViewModelTest {
    private lateinit var api: RecordingApi
    private lateinit var env: FakeEnv
    private lateinit var repo: SettingsRepository
    private val messages = UserMessages()

    @Before fun setUp() {
        Dispatchers.setMain(UnconfinedTestDispatcher())
        SettingsDemo.reset()
    }

    @After fun tearDown() = Dispatchers.resetMain()

    /** Every call answers from the sample account (also when not in demo mode). */
    private fun TestScope.make(demo: Boolean = false): SettingsViewModel {
        SettingsDemo.register()
        api = RecordingApi()
        env = FakeEnv(api, CoroutineScope(UnconfinedTestDispatcher(testScheduler)), demo)
        repo = SettingsRepository(env)
        val vm = SettingsViewModel(repo, messages)
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { vm.state.collect {} }
        return vm
    }

    @Test fun parsesTheSampleAccount() {
        val a = AccountParser.parse(SettingsDemo.current())!!
        assertEquals("Priya Shah", a.me.name)
        assertEquals("priya@example.com", a.email)
        assertEquals(listOf("Northlight Studio", "Taskeni Team"), a.workspaces.map { it.name })
        assertEquals(1, a.invitations)
        assertTrue(a.twoStep)
        assertEquals(8, a.backupCodesLeft)
        assertEquals(true, a.hasPassword)
        assertFalse(a.notify("comments"))
        assertTrue(a.notify("assigned"))
        assertTrue(a.notify("unknown"))
        assertNull(a.theme)
        assertEquals("owner", a.role("ws_demo"))
        assertEquals(5, a.workspaces.first { it.id == "ws_demo" }.memberCount)
    }

    @Test fun signedOutOrSecondStepIsNoAccount() {
        assertNull(AccountParser.parse(JsonObject(mapOf("mfaRequired" to JsonPrimitive(true)))))
        assertNull(AccountParser.parse(kotlinx.serialization.json.JsonNull))
    }

    @Test fun loadsTheAccountAndDeviceState() = runTest {
        val vm = make()
        advanceUntilIdle()
        val s = vm.state.value
        assertEquals("Priya Shah", s.name)
        assertEquals("Owner", s.role)
        assertEquals(Appearance.Dark, s.appearance)
        assertEquals(3, s.unread)
        assertFalse(s.loading)
    }

    @Test fun preferencesAreWrittenWhole() = runTest {
        val vm = make()
        advanceUntilIdle()
        vm.setNotify("comments", true)
        advanceUntilIdle()
        val op = api.applied.single()
        assertEquals("users", op.collection)
        assertEquals("u_priya", op.id)
        val prefs = op.fields!!["prefs"] as JsonObject
        // The whole notify object goes, not just the changed key.
        assertEquals(setOf("assigned", "mentions", "comments", "deadlines"), prefs["notify"]!!.jsonObject.keys)
        assertTrue(vm.state.value.account!!.notify("comments"))

        vm.setAppearance(Appearance.Light)
        advanceUntilIdle()
        val prefs2 = api.applied.last().fields!!["prefs"] as JsonObject
        assertEquals("light", prefs2["theme"]!!.jsonPrimitive.content)
        assertNotNull(prefs2["notify"])
        assertEquals(Appearance.Light, vm.state.value.account!!.theme)
    }

    @Test fun aFailedPreferenceRollsBack() = runTest {
        val vm = make()
        advanceUntilIdle()
        api.failApply = true
        vm.setNotify("assigned", false)
        advanceUntilIdle()
        assertTrue(vm.state.value.account!!.notify("assigned"))
        assertEquals("Couldn't save the change", vm.state.value.work.error?.first)
        vm.dismissError()
        assertNull(vm.state.value.work.error)
    }

    @Test fun profileSavesNameAndTitle() = runTest {
        val vm = make()
        advanceUntilIdle()
        vm.saveProfile("Priya Shah", "Marketing lead") // unchanged: nothing sent
        vm.saveProfile("  ", "Lead")                    // blank name: never sent
        assertTrue(api.applied.isEmpty())
        vm.saveProfile("Priya S. Shah", "Head of marketing")
        advanceUntilIdle()
        assertEquals(mapOf("name" to "Priya S. Shah", "title" to "Head of marketing"), api.applied.single().fields)
        assertEquals("Priya S. Shah", vm.state.value.name)
        assertTrue(env.log.contains("name Priya S. Shah"))
    }

    @Test fun switchingRelinksTheDevice() = runTest {
        val vm = make()
        advanceUntilIdle()
        val side = vm.state.value.account!!.workspaces.first { it.id == "ws_side" }
        vm.switchWorkspace(side)
        advanceUntilIdle()
        assertEquals("devices:link ws_side", api.calls.first())
        assertEquals("relink tk_new ws_side Northlight Studio", env.log.first())
        assertTrue(env.log.contains("refreshAll"))
        // The server remembers the last workspace.
        assertEquals(mapOf("currentWorkspaceId" to "ws_side"), api.applied.single().fields)
        assertNull(vm.state.value.work.switchingTo)
        assertEquals("Northlight Studio", vm.state.value.workspaceName)
    }

    @Test fun switchingFailsWithoutAToken() = runTest {
        val vm = make()
        advanceUntilIdle()
        api.linkReply = kotlinx.serialization.json.JsonNull
        vm.switchWorkspace(vm.state.value.account!!.workspaces.first { it.id == "ws_side" })
        advanceUntilIdle()
        assertEquals("Couldn't switch workspace", vm.state.value.work.error?.first)
        assertTrue(env.log.none { it.startsWith("relink") })
    }

    @Test fun demoSwitchStaysOnTheDevice() = runTest {
        val vm = make(demo = true)
        advanceUntilIdle()
        vm.switchWorkspace(vm.state.value.account!!.workspaces.first { it.id == "ws_side" })
        advanceUntilIdle()
        assertTrue(api.calls.isEmpty())
        assertEquals("relink tk_demo ws_side Northlight Studio", env.log.first())
        assertEquals("ws_side", vm.state.value.account!!.currentWorkspaceId)
    }

    @Test fun securityCalls() = runTest {
        val vm = make()
        advanceUntilIdle()
        vm.changePassword("old-pass", "short")     // too short: ignored
        vm.changePassword("old-pass", "newpass12")
        vm.signOutOtherSessions()
        advanceUntilIdle()
        assertEquals(listOf("account:changePassword", "account:signOutOtherSessions"), api.calls)
        assertTrue(vm.state.value.work.passwordChanged)
    }

    @Test fun rules() {
        assertTrue(PasswordRules.canUpdate("a", "abcdefg1", "abcdefg1"))
        assertFalse(PasswordRules.canUpdate("a", "abcdefg1", "abcdefg2"))
        assertTrue(PasswordRules.hint("abcdefg1", "x").second)
        assertEquals(ServerConfig.Local, ServerRules.parse(ServerConfig.Mode.Local, "", ""))
        assertNull(ServerRules.parse(ServerConfig.Mode.Custom, "app.example.com", "https://a.convex.site"))
        val custom = ServerRules.parse(ServerConfig.Mode.Custom, "https://app.example.com", "https://happy-cat-1.convex.site")!!
        assertEquals("https://happy-cat-1.convex.cloud", custom.cloudUrl)
        assertEquals("https://app.taskeni.app/settings/billing", SettingsLinks.web(ServerConfig.Production, "billing"))
    }
}
