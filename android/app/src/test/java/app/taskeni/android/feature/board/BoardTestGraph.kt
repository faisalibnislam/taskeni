package app.taskeni.android.feature.board

import android.content.Context
import app.taskeni.android.data.ApiProvider
import app.taskeni.android.data.AppScope
import app.taskeni.android.data.BoardRepository
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.DemoApi
import app.taskeni.android.data.HomeRepository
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
import app.taskeni.android.network.ConvexHttp
import app.taskeni.android.network.RestClient
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.session.ConvexSession
import app.taskeni.android.session.SessionStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import okhttp3.OkHttpClient
import java.time.LocalDate

/** The snapshot table in memory. */
class FakeSnapshotDao : SnapshotDao {
    private val rows = MutableStateFlow<Map<Pair<String, String>, SnapshotEntity>>(emptyMap())
    override fun observe(account: String, key: String): Flow<String?> = rows.map { it[account to key]?.json }.distinctUntilChanged()
    override suspend fun get(account: String, key: String): String? = rows.value[account to key]?.json
    override suspend fun keys(account: String, prefix: String): List<String> =
        rows.value.keys.filter { it.first == account && it.second.startsWith(prefix) }.map { it.second }
    override suspend fun put(entity: SnapshotEntity) = rows.update { it + ((entity.account to entity.key) to entity) }
    override suspend fun delete(account: String, key: String) = rows.update { it - (account to key) }
    override suspend fun clear(account: String) = rows.update { m -> m.filterKeys { it.first != account } }
    override suspend fun trim(account: String, prefix: String, keep: Int) = Unit
}

class FakePendingOpDao : PendingOpDao {
    private val ops = MutableStateFlow<List<PendingOpEntity>>(emptyList())
    override fun observe(account: String): Flow<List<PendingOpEntity>> = ops.map { l -> l.filter { it.account == account } }
    override suspend fun pending(account: String): List<PendingOpEntity> = ops.value.filter { it.account == account && it.failure == null }
    override suspend fun put(op: PendingOpEntity) = ops.update { l -> l.filter { it.id != op.id } + op }
    override suspend fun delete(id: String) = ops.update { l -> l.filter { it.id != id } }
}

/** A view-model test's world: the real repositories over [DemoApi] and an in-memory cache. */
class BoardTestGraph(context: Context, today: LocalDate = LocalDate.now()) {
    val session = SessionStore(context)
    val demo = DemoApi().also { it.reset(today) }
    private val http = OkHttpClient()
    private val remote = RemoteApi(
        RestClient(http, { ServerConfig.Production }, { null }, "test"),
        ConvexSession(ConvexHttp(http) { ServerConfig.Production }, session),
    )
    val apis = ApiProvider(session, remote, demo)
    val cache = SnapshotCache(FakeSnapshotDao(), flowOf("demo")) { "demo" }
    val queue = OfflineQueue(FakePendingOpDao(), session, SyncScheduler(context))
    val tasks = TaskRepository(apis, cache, queue, AppScope())
    val board = BoardRepository(apis, cache, tasks)
    val boards = BoardsRepository(apis, cache)
    val home = HomeRepository(apis, cache)
    val messages = UserMessages()

    suspend fun start() {
        session.startDemo()
        home.refresh()
    }
}

/** The remembered view, in memory. */
class MemoryViewPrefs(context: Context) : BoardViewPrefs(context) {
    val saved = mutableMapOf<String, BoardView>()
    override suspend fun get(boardId: String): BoardView? = saved[boardId]
    override suspend fun set(boardId: String, view: BoardView) {
        saved[boardId] = view
    }
}
