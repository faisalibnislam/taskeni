package app.taskeni.android.data

import androidx.room3.Dao
import androidx.room3.Database
import androidx.room3.Entity
import androidx.room3.Query
import androidx.room3.RoomDatabase
import androidx.room3.Upsert
import app.taskeni.android.network.Wire
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.serialization.KSerializer

/**
 * The last server answer for one screen (`home`, `inbox`, `board/<id>`, `task/<id>`, …), per account.
 * Screens read these through Flows, so the app opens instantly and works offline; refreshes and
 * optimistic edits write them.
 */
@Entity(tableName = "snapshots", primaryKeys = ["account", "key"])
data class SnapshotEntity(
    val account: String,
    val key: String,
    val json: String,
    val updatedAt: Long,
)

/** A write made offline (or that failed to send), replayed in order by [SyncWorker]. */
@Entity(tableName = "pending_ops", primaryKeys = ["id"])
data class PendingOpEntity(
    val id: String,
    val account: String,
    /** One of [PendingOp.Kind]. */
    val kind: String,
    /** The arguments, as JSON. */
    val payload: String,
    val createdAt: Long,
    val attempts: Int = 0,
    /** Set when the server refused it (kept so the person can retry or discard it). */
    val failure: String? = null,
)

@Dao
interface SnapshotDao {
    @Query("SELECT json FROM snapshots WHERE account = :account AND `key` = :key")
    fun observe(account: String, key: String): Flow<String?>

    @Query("SELECT json FROM snapshots WHERE account = :account AND `key` = :key")
    suspend fun get(account: String, key: String): String?

    @Query("SELECT `key` FROM snapshots WHERE account = :account AND `key` LIKE :prefix || '%'")
    suspend fun keys(account: String, prefix: String): List<String>

    @Upsert
    suspend fun put(entity: SnapshotEntity)

    @Query("DELETE FROM snapshots WHERE account = :account AND `key` = :key")
    suspend fun delete(account: String, key: String)

    @Query("DELETE FROM snapshots WHERE account = :account")
    suspend fun clear(account: String)

    /** Keeps the newest [keep] snapshots whose key starts with [prefix] (board and task pages). */
    @Query(
        "DELETE FROM snapshots WHERE account = :account AND `key` LIKE :prefix || '%' AND `key` NOT IN " +
            "(SELECT `key` FROM snapshots WHERE account = :account AND `key` LIKE :prefix || '%' ORDER BY updatedAt DESC LIMIT :keep)",
    )
    suspend fun trim(account: String, prefix: String, keep: Int)
}

@Dao
interface PendingOpDao {
    @Query("SELECT * FROM pending_ops WHERE account = :account ORDER BY createdAt")
    fun observe(account: String): Flow<List<PendingOpEntity>>

    @Query("SELECT * FROM pending_ops WHERE account = :account AND failure IS NULL ORDER BY createdAt")
    suspend fun pending(account: String): List<PendingOpEntity>

    @Upsert
    suspend fun put(op: PendingOpEntity)

    @Query("DELETE FROM pending_ops WHERE id = :id")
    suspend fun delete(id: String)
}

@Database(entities = [SnapshotEntity::class, PendingOpEntity::class], version = 1, exportSchema = true)
abstract class TaskeniDatabase : RoomDatabase() {
    abstract fun snapshots(): SnapshotDao
    abstract fun pendingOps(): PendingOpDao
}

/** Typed access to the snapshots of the current account. */
class SnapshotCache(private val dao: SnapshotDao, private val accounts: Flow<String>, private val account: () -> String) {
    /** Follows the current account: signing in, switching workspace or demo mode re-points every reader. */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun <T> observe(key: String, serializer: KSerializer<T>): Flow<T?> =
        accounts.distinctUntilChanged().flatMapLatest { dao.observe(it, key) }
            .distinctUntilChanged()
            .map { text -> text?.let { runCatching { Wire.store.decodeFromString(serializer, it) }.getOrNull() } }
            .flowOn(Dispatchers.Default)

    suspend fun <T> get(key: String, serializer: KSerializer<T>): T? =
        dao.get(account(), key)?.let { runCatching { Wire.store.decodeFromString(serializer, it) }.getOrNull() }

    suspend fun <T> put(key: String, serializer: KSerializer<T>, value: T) {
        dao.put(SnapshotEntity(account(), key, Wire.store.encodeToString(serializer, value), System.currentTimeMillis()))
    }

    /** Reads, transforms and writes back one snapshot (no-op if it isn't cached). */
    suspend fun <T> update(key: String, serializer: KSerializer<T>, transform: (T) -> T) {
        val current = get(key, serializer) ?: return
        val next = transform(current)
        if (next != current) put(key, serializer, next)
    }

    suspend fun keys(prefix: String): List<String> = dao.keys(account(), prefix)
    suspend fun delete(key: String) = dao.delete(account(), key)
    suspend fun trim(prefix: String, keep: Int) = dao.trim(account(), prefix, keep)
    suspend fun clear() = dao.clear(account())
}

object CacheKeys {
    const val HOME = "home"
    const val MY_HOME = "home/mine"
    const val INBOX = "inbox"
    const val BOARDS = "boards"
    const val PEOPLE = "people"
    const val MY_TASKS = "tasks/mine"
    const val BOARD_PREFIX = "board/"
    const val TASK_PREFIX = "task/"
    fun board(id: String) = BOARD_PREFIX + id
    fun task(id: String) = TASK_PREFIX + id
}
