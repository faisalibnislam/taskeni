package app.taskeni.android.feature.home

import android.content.Context
import app.taskeni.android.data.ApiProvider
import app.taskeni.android.data.AppRefresher
import app.taskeni.android.data.AppScope
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.Connectivity
import app.taskeni.android.data.DemoApi
import app.taskeni.android.data.HomeRepository
import app.taskeni.android.data.InboxRepository
import app.taskeni.android.data.OfflineQueue
import app.taskeni.android.data.PendingOpDao
import app.taskeni.android.data.PendingOpEntity
import app.taskeni.android.data.RemoteApi
import app.taskeni.android.data.SnapshotCache
import app.taskeni.android.data.SnapshotDao
import app.taskeni.android.data.SnapshotEntity
import app.taskeni.android.data.SyncScheduler
import app.taskeni.android.data.TaskRepository
import app.taskeni.android.data.UserMessages
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.MyHomeData
import app.taskeni.android.model.Person
import app.taskeni.android.network.ConvexHttp
import app.taskeni.android.network.RestClient
import app.taskeni.android.session.ConvexSession
import app.taskeni.android.session.SessionStore
import app.taskeni.android.shell.Navigator
import app.taskeni.android.shell.Tab
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import java.time.LocalDate
import androidx.navigation3.runtime.NavKey

/** The fixed "today" of the demo world in tests and screenshots (a Monday). */
val TEST_TODAY: LocalDate = LocalDate.of(2026, 11, 23)

/** Snapshots in memory instead of Room. */
class MemorySnapshotDao : SnapshotDao {
    private val rows = MutableStateFlow<Map<Pair<String, String>, SnapshotEntity>>(emptyMap())
    override fun observe(account: String, key: String): Flow<String?> = rows.map { it[account to key]?.json }
    override suspend fun get(account: String, key: String): String? = rows.value[account to key]?.json
    override suspend fun keys(account: String, prefix: String): List<String> = rows.value.keys.filter { it.first == account && it.second.startsWith(prefix) }.map { it.second }
    override suspend fun put(entity: SnapshotEntity) = rows.update { it + ((entity.account to entity.key) to entity) }
    override suspend fun delete(account: String, key: String) = rows.update { it - (account to key) }
    override suspend fun clear(account: String) = rows.update { m -> m.filterKeys { it.first != account } }
    override suspend fun trim(account: String, prefix: String, keep: Int) = Unit
}

class MemoryPendingOpDao : PendingOpDao {
    private val ops = MutableStateFlow<List<PendingOpEntity>>(emptyList())
    override fun observe(account: String): Flow<List<PendingOpEntity>> = ops.map { l -> l.filter { it.account == account } }
    override suspend fun pending(account: String) = ops.value.filter { it.account == account && it.failure == null }
    override suspend fun put(op: PendingOpEntity) = ops.update { l -> l.filter { it.id != op.id } + op }
    override suspend fun delete(id: String) = ops.update { l -> l.filter { it.id != id } }
}

/**
 * The app's real data layer over [DemoApi] (sample data, no network), with the cache in memory.
 * Needs Robolectric for the Context.
 */
class HomeTestGraph(context: Context) {
    val session = SessionStore(context)
    val demo = DemoApi().apply { reset(TEST_TODAY) }
    private val http = OkHttpClient()
    private val remote = RemoteApi(
        RestClient(http, { session.state.value.server }, { session.state.value.token }, "test"),
        ConvexSession(ConvexHttp(http) { session.state.value.server }, session),
    )
    val apis = ApiProvider(session, remote, demo)
    val cache = SnapshotCache(MemorySnapshotDao(), flowOf("demo")) { "demo" }
    val messages = UserMessages()
    val scope = AppScope()
    private val queue = OfflineQueue(MemoryPendingOpDao(), session, SyncScheduler(context))
    val tasks = TaskRepository(apis, cache, queue, scope)
    val home = HomeRepository(apis, cache)
    val inbox = InboxRepository(apis, cache)
    val boards = BoardsRepository(apis, cache)
    val refresher = AppRefresher(session, apis, queue, home, inbox, boards, Connectivity(context), messages, scope)
    val quick = TaskQuickActions(tasks, messages, session)

    init {
        runBlocking { session.startDemo() }
    }
}

/** Demo answers as fixtures for content tests and screenshots. */
object DemoFixtures {
    data class Data(val home: HomeData, val mine: MyHomeData, val inbox: InboxPage, val people: List<Person>)

    fun load(): Data = runBlocking {
        val api = DemoApi().apply { reset(TEST_TODAY) }
        Data(api.home(), api.myHome(TEST_TODAY, 0), api.inbox(60, null), api.people())
    }
}

/** Records navigation for content tests. */
class FakeNavigator : Navigator {
    val pushed = mutableListOf<NavKey>()
    val selected = mutableListOf<Tab>()
    override var currentTab: Tab = Tab.Home
    override fun select(tab: Tab) { selected += tab; currentTab = tab }
    override fun push(key: NavKey) { pushed += key }
    override fun back() = Unit
    override fun quickAdd(boardId: String?, listId: String?, text: String?) = Unit
    override fun openPath(path: String) = Unit
}
