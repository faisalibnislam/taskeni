package app.taskeni.android.feature.task

import app.taskeni.android.data.ApiProvider
import app.taskeni.android.data.AppScope
import app.taskeni.android.data.BoardRepository
import app.taskeni.android.data.BoardsRepository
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
import app.taskeni.android.data.UserMessage
import app.taskeni.android.data.UserMessages
import app.taskeni.android.network.ConvexHttp
import app.taskeni.android.network.RestClient
import app.taskeni.android.session.ConvexSession
import app.taskeni.android.session.SessionStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import org.robolectric.RuntimeEnvironment
import java.util.Collections

/** In-memory snapshots, standing in for Room in JVM tests. */
class MemorySnapshotDao : SnapshotDao {
    private val rows = MutableStateFlow<Map<Pair<String, String>, SnapshotEntity>>(emptyMap())
    override fun observe(account: String, key: String): Flow<String?> = rows.map { it[account to key]?.json }
    override suspend fun get(account: String, key: String): String? = rows.value[account to key]?.json
    override suspend fun keys(account: String, prefix: String): List<String> = rows.value.keys.filter { it.first == account && it.second.startsWith(prefix) }.map { it.second }
    override suspend fun put(entity: SnapshotEntity) { synchronized(this) { rows.value = rows.value + ((entity.account to entity.key) to entity) } }
    override suspend fun delete(account: String, key: String) { synchronized(this) { rows.value = rows.value - (account to key) } }
    override suspend fun clear(account: String) { synchronized(this) { rows.value = rows.value.filterKeys { it.first != account } } }
    override suspend fun trim(account: String, prefix: String, keep: Int) = Unit
}

class MemoryPendingOpDao : PendingOpDao {
    val ops = MutableStateFlow<List<PendingOpEntity>>(emptyList())
    override fun observe(account: String): Flow<List<PendingOpEntity>> = ops.map { l -> l.filter { it.account == account } }
    override suspend fun pending(account: String) = ops.value.filter { it.account == account && it.failure == null }
    override suspend fun put(op: PendingOpEntity) { ops.value = ops.value.filter { it.id != op.id } + op }
    override suspend fun delete(id: String) { ops.value = ops.value.filter { it.id != id } }
}

/** The real repositories over [DemoApi] and in-memory storage, in a demo session. Needs Robolectric. */
class DemoStack {
    val context = RuntimeEnvironment.getApplication()
    val session = SessionStore(context).also { runBlocking { it.startDemo() } }
    val demo = DemoApi()
    private val http = OkHttpClient()
    val remote = RemoteApi(
        RestClient(http, { session.state.value.server }, { null }, "test"),
        ConvexSession(ConvexHttp(http) { session.state.value.server }, session),
    )
    val apis = ApiProvider(session, remote, demo)
    val cache = SnapshotCache(MemorySnapshotDao(), session.state.map { it.accountKey }) { session.state.value.accountKey }
    val queue = OfflineQueue(MemoryPendingOpDao(), session, SyncScheduler(context))
    val tasks = TaskRepository(apis, cache, queue, AppScope())
    val boardRepo = BoardRepository(apis, cache, tasks)
    val boards = BoardsRepository(apis, cache)
    val home = HomeRepository(apis, cache)
    val inbox = InboxRepository(apis, cache)
    val messages = UserMessages()
    val page = TaskPageRepository(tasks, boardRepo, boards, home, inbox, apis, session, cache)

    /** Everything posted to the snackbar. */
    val shown: MutableList<UserMessage> = Collections.synchronizedList(mutableListOf())

    init {
        CoroutineScope(Dispatchers.Default).launch(start = CoroutineStart.UNDISPATCHED) { messages.messages.collect { shown += it } }
    }

    fun texts(): List<String> = synchronized(shown) { shown.map { it.text } }
}
