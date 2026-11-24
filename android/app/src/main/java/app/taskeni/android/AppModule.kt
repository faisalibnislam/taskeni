package app.taskeni.android

import android.app.Application
import android.content.Context
import android.os.StrictMode
import androidx.hilt.work.HiltWorkerFactory
import androidx.room3.Room
import androidx.sqlite.driver.AndroidSQLiteDriver
import androidx.work.Configuration
import app.taskeni.android.data.AppRefresher
import app.taskeni.android.data.PendingOpDao
import app.taskeni.android.data.RemoteApi
import app.taskeni.android.data.SnapshotCache
import app.taskeni.android.data.SyncScheduler
import app.taskeni.android.data.TaskeniDatabase
import app.taskeni.android.network.ConvexHttp
import app.taskeni.android.network.RestClient
import app.taskeni.android.session.ConvexSession
import app.taskeni.android.session.NativeAuth
import app.taskeni.android.session.SessionStore
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.HiltAndroidApp
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import kotlinx.coroutines.flow.map
import okhttp3.Cache
import okhttp3.ConnectionPool
import okhttp3.OkHttpClient
import java.io.File
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import javax.inject.Singleton

@HiltAndroidApp
class TaskeniApplication : Application(), Configuration.Provider {
    @Inject lateinit var workerFactory: HiltWorkerFactory
    @Inject lateinit var refresher: AppRefresher
    @Inject lateinit var sync: SyncScheduler

    override val workManagerConfiguration: Configuration
        get() = Configuration.Builder().setWorkerFactory(workerFactory).build()

    override fun onCreate() {
        super.onCreate()
        if (BuildConfig.DEBUG) {
            StrictMode.setThreadPolicy(StrictMode.ThreadPolicy.Builder().detectNetwork().detectCustomSlowCalls().penaltyLog().build())
        }
        refresher.start()
        sync.schedulePeriodic()
    }
}

@Module
@InstallIn(SingletonComponent::class)
object AppModule {
    @Provides @Singleton
    fun okHttp(@ApplicationContext context: Context): OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(120, TimeUnit.SECONDS)
        .callTimeout(180, TimeUnit.SECONDS)
        .connectionPool(ConnectionPool(5, 5, TimeUnit.MINUTES))
        .cache(Cache(File(context.cacheDir, "http"), 10L * 1024 * 1024))
        .retryOnConnectionFailure(true)
        .build()

    @Provides @Singleton
    fun sessionStore(@ApplicationContext context: Context) = SessionStore(context)

    @Provides @Singleton
    fun convexHttp(http: OkHttpClient, session: SessionStore) = ConvexHttp(http) { session.state.value.server }

    @Provides @Singleton
    fun convexSession(convex: ConvexHttp, session: SessionStore) = ConvexSession(convex, session)

    @Provides @Singleton
    fun nativeAuth(convex: ConvexHttp, session: SessionStore) = NativeAuth(convex) { session.state.value.server.appUrl }

    @Provides @Singleton
    fun restClient(http: OkHttpClient, session: SessionStore) =
        RestClient(http, { session.state.value.server }, { session.state.value.token }, "Taskeni-Android/${BuildConfig.VERSION_NAME}")

    @Provides @Singleton
    fun remoteApi(rest: RestClient, convex: ConvexSession) = RemoteApi(rest, convex)

    @Provides @Singleton
    fun database(@ApplicationContext context: Context): TaskeniDatabase =
        Room.databaseBuilder<TaskeniDatabase>(context, context.getDatabasePath("taskeni.db").absolutePath)
            // The platform SQLite: the bundled driver added ~1.2 MB of native code per ABI.
            .setDriver(AndroidSQLiteDriver())
            .fallbackToDestructiveMigration(dropAllTables = true)
            .build()

    @Provides @Singleton
    fun snapshotCache(db: TaskeniDatabase, session: SessionStore) =
        SnapshotCache(db.snapshots(), session.state.map { it.accountKey }) { session.state.value.accountKey }

    @Provides
    fun pendingOps(db: TaskeniDatabase): PendingOpDao = db.pendingOps()
}
