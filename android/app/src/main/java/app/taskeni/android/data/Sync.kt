package app.taskeni.android.data

import android.content.Context
import androidx.hilt.work.HiltWorker
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import app.taskeni.android.network.ApiException
import app.taskeni.android.session.SessionStore
import dagger.assisted.Assisted
import dagger.assisted.AssistedInject
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.launch
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import javax.inject.Singleton

/** Schedules the background sync: once when there's something to send, and every few hours. */
@Singleton
class SyncScheduler @Inject constructor(@ApplicationContext private val context: Context) {
    private val online = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()

    fun schedule() {
        WorkManager.getInstance(context).enqueueUniqueWork(
            "taskeni-sync",
            ExistingWorkPolicy.KEEP,
            OneTimeWorkRequestBuilder<SyncWorker>()
                .setConstraints(online)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build(),
        )
    }

    /** Keeps widgets and the cache fresh while the app is closed. */
    fun schedulePeriodic() {
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            "taskeni-periodic",
            ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<SyncWorker>(3, TimeUnit.HOURS).setConstraints(online).build(),
        )
    }

    fun cancelAll() = WorkManager.getInstance(context).cancelAllWork()
}

@HiltWorker
class SyncWorker @AssistedInject constructor(
    @Assisted context: Context,
    @Assisted params: WorkerParameters,
    private val session: SessionStore,
    private val refresher: AppRefresher,
) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        session.load()
        if (!session.state.value.isLinked || session.state.value.demo) return Result.success()
        return if (refresher.refreshAll(force = true)) Result.success() else Result.retry()
    }
}

/**
 * Refreshes everything the app shows (Home, My work, Inbox, Boards, people) and sends queued writes,
 * on launch, on return to the foreground and on reconnect, at most every 30 s (AppState.swift:348-364).
 */
@Singleton
class AppRefresher @Inject constructor(
    private val session: SessionStore,
    private val apis: ApiProvider,
    private val queue: OfflineQueue,
    private val home: HomeRepository,
    private val inbox: InboxRepository,
    private val boards: BoardsRepository,
    private val connectivity: Connectivity,
    private val messages: UserMessages,
    private val scope: AppScope,
) {
    private val mutex = Mutex()
    private var last = 0L
    private val _refreshing = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = _refreshing.asStateFlow()

    /** Signed-out replies end the session; the shell then shows sign-in. */
    private val _signedOut = MutableStateFlow(false)
    val signedOut: StateFlow<Boolean> = _signedOut.asStateFlow()

    fun start() {
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) {
                scope.launch { refreshAll() }
            }
        })
        scope.launch {
            connectivity.online.drop(1).distinctUntilChanged().filter { it }.collect { refreshAll(force = true) }
        }
    }

    /** Returns false when the network failed (so a worker retries). */
    suspend fun refreshAll(force: Boolean = false): Boolean = mutex.withLock {
        // The first foreground refresh of a cold start can come before the session finished loading.
        session.load()
        val s = session.state.value
        if (!s.isLinked) return@withLock true
        val now = System.currentTimeMillis()
        if (!force && now - last < 30_000) return@withLock true
        last = now
        _refreshing.value = true
        var ok = true
        try {
            queue.flush(apis.api)
            val results = coroutineScope {
                listOf(
                    async { runCatching { home.refresh() } },
                    async { runCatching { home.refreshMine() } },
                    async { runCatching { inbox.refresh() } },
                    async { runCatching { boards.refresh() } },
                    async { runCatching { boards.refreshPeople() } },
                ).awaitAll()
            }
            results.firstNotNullOfOrNull { it.exceptionOrNull() }?.let { throw it }
        } catch (e: ApiException.SignedOut) {
            _signedOut.value = true
            ok = true
        } catch (e: ApiException) {
            ok = !e.retryable
        } catch (e: Exception) {
            ok = false
        } finally {
            _refreshing.value = false
        }
        ok
    }

    /** Runs one refresh and reports failures to the person (pull to refresh). */
    suspend fun refreshNow(block: suspend () -> Unit) {
        try {
            block()
        } catch (e: ApiException.SignedOut) {
            _signedOut.value = true
        } catch (e: ApiException) {
            messages.error(e)
        }
    }

    fun clearSignedOut() { _signedOut.value = false }
}
