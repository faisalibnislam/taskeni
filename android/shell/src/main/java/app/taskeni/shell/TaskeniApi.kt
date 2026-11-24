package app.taskeni.shell

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNamingStrategy
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * The few REST calls the shell makes without the web view (widgets, share, shortcuts, push), on the
 * device token from the `link` message: `<apiBase>/api/v1/…` with `Authorization: Bearer tk_…`
 * (docs/android/api-contract.md).
 */
class TaskeniApi(
    private val link: DeviceStore.Link,
    private val client: OkHttpClient = sharedClient,
    private val userAgent: String = "TaskeniAndroid",
) {
    suspend fun home(): Home = get("home", Home.serializer())
    suspend fun boards(): Boards = get("boards", Boards.serializer())

    /** `POST /tasks`; the client key makes a retried share create one task, not two. */
    suspend fun createTask(boardId: String, title: String, description: String?, clientKey: String): TaskSummary {
        val body = buildJsonObject {
            put("board", boardId)
            put("title", title)
            if (!description.isNullOrBlank()) put("description", description)
            put("client_key", clientKey)
        }
        return send("POST", "tasks", body, TaskSummary.serializer(), clientKey)
    }

    /** `POST /devices/push`: this device's FCM token (accepted once the server sends FCM). */
    suspend fun registerPush(token: String) {
        val body = buildJsonObject { put("provider", "fcm"); put("platform", "android"); put("token", token); put("environment", "production"); put("bundleId", "app.taskeni.android") }
        send("POST", "devices/push", body, Ignored.serializer(), null)
    }

    private suspend fun <T> get(path: String, out: KSerializer<T>): T = send("GET", path, null, out, null)

    private suspend fun <T> send(method: String, path: String, body: JsonObject?, out: KSerializer<T>, idem: String?): T = withContext(Dispatchers.IO) {
        val req = Request.Builder()
            .url(link.apiBase.trimEnd('/') + "/api/v1/" + path)
            .header("Authorization", "Bearer ${link.token}")
            .header("Accept", "application/json")
            .header("User-Agent", userAgent)
            .apply { if (idem != null) header("Idempotency-Key", idem) }
            .method(method, body?.toString()?.toRequestBody(JSON))
            .build()
        client.newCall(req).execute().use { r ->
            val text = r.body.string()
            when {
                r.code == 401 -> throw ApiError.SignedOut()
                !r.isSuccessful -> throw ApiError.Http(r.code, text.take(300))
                else -> if (out == Ignored.serializer()) {
                    @Suppress("UNCHECKED_CAST")
                    Ignored as T
                } else wire.decodeFromString(out, text)
            }
        }
    }

    sealed class ApiError(message: String) : IOException(message) {
        class SignedOut : ApiError("The device token was revoked")
        class Http(val code: Int, body: String) : ApiError("HTTP $code: $body")
    }

    @Serializable data object Ignored

    @Serializable
    data class TaskSummary(
        val id: String,
        val key: String = "",
        val title: String = "",
        val board: String = "",
        val boardId: String = "",
        val dueDate: String? = null,
        val dueTime: String? = null,
        val done: Boolean = false,
        val priority: String = "none",
    )

    @Serializable data class Counts(val overdue: Int = 0, val today: Int = 0)
    @Serializable data class RunningTimer(val id: String, val key: String = "", val title: String = "", val board: String = "", val boardId: String = "", val startedAt: Double = 0.0)
    @Serializable data class Workspace(val id: String, val name: String = "")

    @Serializable
    data class Home(
        val today: String,
        val workspace: Workspace? = null,
        val counts: Counts = Counts(),
        val overdue: List<TaskSummary> = emptyList(),
        val dueToday: List<TaskSummary> = emptyList(),
        val unread: Int = 0,
        val runningTimer: RunningTimer? = null,
    )

    @Serializable data class BoardEntry(val id: String, val name: String = "", val colorHex: String? = null, val starred: Boolean = false, val category: String? = null)
    @Serializable data class Boards(val workspace: Workspace? = null, val boards: List<BoardEntry> = emptyList())

    companion object {
        private val JSON = "application/json; charset=utf-8".toMediaType()

        @OptIn(ExperimentalSerializationApi::class)
        val wire = Json { ignoreUnknownKeys = true; namingStrategy = JsonNamingStrategy.SnakeCase; explicitNulls = false; coerceInputValues = true }

        val sharedClient: OkHttpClient by lazy {
            OkHttpClient.Builder().connectTimeout(15, TimeUnit.SECONDS).readTimeout(20, TimeUnit.SECONDS).build()
        }
    }
}
