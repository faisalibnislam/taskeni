package app.taskeni.android.network

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNamingStrategy
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.Call
import okhttp3.Callback
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import java.io.IOException
import java.math.BigDecimal
import kotlin.coroutines.resumeWithException

/** Which backend the app talks to (docs/android/api-contract.md §1). */
data class ServerConfig(val mode: Mode, val appUrl: String, val apiUrl: String, val cloudUrl: String) {
    enum class Mode { Production, Local, Custom }

    val label: String get() = when (mode) {
        Mode.Production -> "Production"
        Mode.Local -> "Local"
        Mode.Custom -> "Custom"
    }

    companion object {
        val Production = ServerConfig(
            Mode.Production,
            appUrl = "https://app.taskeni.app",
            apiUrl = "https://intent-heron-742.convex.site",
            cloudUrl = "https://intent-heron-742.convex.cloud",
        )

        /** The local dev backend, seen from the emulator (10.0.2.2 is the host's loopback). */
        val Local = ServerConfig(
            Mode.Local,
            appUrl = "http://10.0.2.2:3100",
            apiUrl = "http://10.0.2.2:3213",
            cloudUrl = "http://10.0.2.2:3212",
        )

        /** A custom site URL; the Convex cloud URL is derived as the iOS app does. */
        fun custom(apiUrl: String, appUrl: String): ServerConfig {
            val url = apiUrl.trimEnd('/').toHttpUrl()
            val cloud = if (url.host.endsWith(".convex.site")) {
                url.newBuilder().host(url.host.removeSuffix(".convex.site") + ".convex.cloud").build()
            } else {
                url.newBuilder().port(url.port - 1).build()
            }
            return ServerConfig(Mode.Custom, appUrl.trimEnd('/'), url.toString().trimEnd('/'), cloud.toString().trimEnd('/'))
        }
    }
}

@OptIn(ExperimentalSerializationApi::class)
object Wire {
    /** REST: snake_case keys. */
    val rest = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
        coerceInputValues = true
        isLenient = true
        namingStrategy = JsonNamingStrategy.SnakeCase
    }

    /** Convex function arguments and results: the documents' own camelCase keys. */
    val convex = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
        coerceInputValues = true
        encodeDefaults = true
    }

    /** Local storage (Room snapshots, preferences). Same key style as REST so cached JSON round-trips. */
    val store = rest

    private val JSON_TYPE = "application/json; charset=utf-8".toMediaType()
    fun body(json: JsonElement) = json.toString().toRequestBody(JSON_TYPE)

    /** A cursor or timestamp as plain decimal text (never "1.7E12"). */
    fun plain(value: Double): String = BigDecimal(value.toString()).toPlainString()
}

/** Why a call failed, in the terms the UI cares about. */
sealed class ApiException(message: String) : IOException(message) {
    /** No connection, a timeout or a 5xx: worth retrying, and writes may be queued. */
    class Offline(message: String = "You're offline.") : ApiException(message)
    /** The token or session is no longer valid: sign in again. */
    class SignedOut(message: String = "Sign in to continue.") : ApiException(message)
    /** The second sign-in step is needed. */
    class SecondStep(message: String) : ApiException(message)
    class RateLimited(val retryAfterSeconds: Long?) : ApiException("Too many requests. Try again in a moment.")
    class Forbidden(message: String) : ApiException(message)
    class NotFound(message: String) : ApiException(message)
    /** The server refused the request with a message meant for people. */
    class Rejected(message: String) : ApiException(message)
    class Server(message: String = "Something went wrong on our end. Try again in a moment.") : ApiException(message)

    val retryable: Boolean get() = this is Offline || this is RateLimited || this is Server
}

/** Runs an OkHttp call as a cancellable suspend function. */
internal suspend fun Call.await(): Response = suspendCancellableCoroutine { cont ->
    cont.invokeOnCancellation { runCatching { cancel() } }
    enqueue(object : Callback {
        override fun onFailure(call: Call, e: IOException) {
            if (cont.isActive) cont.resumeWithException(ApiException.Offline(e.message ?: "You're offline."))
        }

        override fun onResponse(call: Call, response: Response) {
            cont.resume(response) { _, _, _ -> response.close() }
        }
    })
}

/**
 * REST client for `<apiUrl>/api/v1/...` with the device token (`Bearer tk_…`).
 * Errors map to [ApiException] as on iOS (`APIClient.swift:241-252`).
 */
class RestClient(
    private val http: OkHttpClient,
    private val server: () -> ServerConfig,
    private val token: () -> String?,
    private val userAgent: String,
) {
    suspend fun <T> get(path: List<String>, query: Map<String, String?> = emptyMap(), out: KSerializer<T>): T =
        decode(send("GET", path, query, null), out)

    suspend fun <T> post(path: List<String>, body: JsonObject = JsonObject(emptyMap()), out: KSerializer<T>, idempotencyKey: String? = null): T =
        decode(send("POST", path, emptyMap(), body, idempotencyKey), out)

    suspend fun <T> patch(path: List<String>, body: JsonObject, out: KSerializer<T>): T =
        decode(send("PATCH", path, emptyMap(), body), out)

    suspend fun delete(path: List<String>) {
        send("DELETE", path, emptyMap(), null)
    }

    /** For calls whose result we don't read. */
    suspend fun postIgnoring(path: List<String>, body: JsonObject = JsonObject(emptyMap())) {
        send("POST", path, emptyMap(), body)
    }

    private fun url(path: List<String>, query: Map<String, String?>): HttpUrl {
        val b = (server().apiUrl.trimEnd('/') + "/api/v1").toHttpUrl().newBuilder()
        path.forEach { b.addPathSegment(it) }
        query.forEach { (k, v) -> if (v != null) b.addQueryParameter(k, v) }
        return b.build()
    }

    private suspend fun send(method: String, path: List<String>, query: Map<String, String?>, body: JsonObject?, idempotencyKey: String? = null): String {
        val tk = token() ?: throw ApiException.SignedOut()
        val req = Request.Builder()
            .url(url(path, query))
            .header("Authorization", "Bearer $tk")
            .header("Accept", "application/json")
            .header("User-Agent", userAgent)
            .apply { if (idempotencyKey != null) header("Idempotency-Key", idempotencyKey) }
            .method(method, body?.let { Wire.body(it) })
            .build()
        val response = http.newCall(req).await()
        return withContext(Dispatchers.IO) {
            response.use { r ->
                val text = r.body.string()
                if (r.isSuccessful) return@withContext text
                val message = runCatching {
                    Wire.rest.parseToJsonElement(text).jsonObject["error"]?.jsonObject?.get("message")?.jsonPrimitive?.contentOrNull
                }.getOrNull()
                throw when (r.code) {
                    401 -> ApiException.SignedOut()
                    403 -> ApiException.Forbidden(message ?: "You don't have access to that.")
                    404 -> ApiException.NotFound(message ?: "Not found.")
                    429 -> ApiException.RateLimited(r.header("Retry-After")?.toLongOrNull())
                    in 500..599 -> ApiException.Server()
                    else -> ApiException.Rejected(message ?: "Something went wrong. Try again.")
                }
            }
        }
    }

    private suspend fun <T> decode(text: String, out: KSerializer<T>): T = withContext(Dispatchers.Default) {
        Wire.rest.decodeFromString(out, text.ifBlank { "{}" })
    }
}

/**
 * Convex function calls over HTTP: `POST <cloudUrl>/api/query|mutation|action`
 * (docs/android/api-contract.md §1, `ConvexClient.swift:109-138`).
 */
class ConvexHttp(private val http: OkHttpClient, private val server: () -> ServerConfig) {
    enum class Kind(val path: String) { Query("query"), Mutation("mutation"), Action("action") }

    suspend fun call(kind: Kind, function: String, args: JsonObject, jwt: String?): JsonElement {
        val payload = buildJsonObject {
            put("path", JsonPrimitive(function))
            put("args", args)
            put("format", JsonPrimitive("json"))
        }
        val req = Request.Builder()
            .url(server().cloudUrl.trimEnd('/') + "/api/" + kind.path)
            .header("Accept", "application/json")
            .apply { if (jwt != null) header("Authorization", "Bearer $jwt") }
            .post(Wire.body(payload))
            .build()
        val response = http.newCall(req).await()
        val text = withContext(Dispatchers.IO) { response.use { r ->
            if (r.code == 401 || r.code == 403) throw ApiException.SignedOut()
            if (r.code == 429) throw ApiException.RateLimited(r.header("Retry-After")?.toLongOrNull())
            if (r.code >= 500 && r.body.contentLength() == 0L) throw ApiException.Server()
            r.body.string()
        } }
        val root = runCatching { Wire.convex.parseToJsonElement(text).jsonObject }.getOrElse { throw ApiException.Server() }
        val status = root["status"]?.jsonPrimitive?.contentOrNull
        if (status == "success") return root["value"] ?: JsonNull
        val errorData = root["errorData"]?.let { el -> (el as? JsonPrimitive)?.contentOrNull ?: el.toString() }
        val errorMessage = root["errorMessage"]?.jsonPrimitive?.contentOrNull ?: ""
        throw mapError(errorMessage, errorData)
    }

    companion object {
        const val SIGN_IN_TO_CONTINUE = "Sign in to continue."
        const val SECOND_STEP = "Enter the code from your authenticator app to continue."

        fun mapError(errorMessage: String, errorData: String?): ApiException = when {
            errorData == SIGN_IN_TO_CONTINUE -> ApiException.SignedOut()
            errorData == SECOND_STEP -> ApiException.SecondStep(SECOND_STEP)
            errorMessage.contains("Unauthenticated") || errorMessage.contains("Could not verify OIDC token") -> ApiException.SignedOut()
            !errorData.isNullOrBlank() -> ApiException.Rejected(errorData.trim('"'))
            else -> ApiException.Rejected(friendlyAuthError(errorMessage))
        }

        /** Convex Auth's raw errors in words (NativeAuth.swift:172-179). */
        fun friendlyAuthError(raw: String): String = when {
            raw.contains("InvalidSecret") || raw.contains("InvalidAccountId") || raw.contains("Invalid credentials") ->
                "That email and password don't match. Check them and try again."
            raw.contains("TooManyFailedAttempts") -> "Too many attempts. Wait a few minutes and try again."
            raw.contains("Invalid code") -> "That code didn't work. Check it and try again."
            raw.isBlank() -> "Couldn't sign in. Try again."
            else -> raw.substringAfter("Uncaught Error: ").substringBefore("\n").ifBlank { "Couldn't sign in. Try again." }
        }
    }
}

/** Small helpers for building JSON bodies. */
fun json(vararg pairs: Pair<String, Any?>): JsonObject = JsonObject(pairs.associate { (k, v) -> k to v.toJson() })

fun Any?.toJson(): JsonElement = when (this) {
    null -> JsonNull
    is JsonElement -> this
    is String -> JsonPrimitive(this)
    is Number -> JsonPrimitive(this)
    is Boolean -> JsonPrimitive(this)
    is Map<*, *> -> JsonObject(entries.associate { (k, v) -> k.toString() to v.toJson() })
    is Iterable<*> -> kotlinx.serialization.json.JsonArray(map { it.toJson() })
    is Array<*> -> kotlinx.serialization.json.JsonArray(map { it.toJson() })
    else -> JsonPrimitive(toString())
}
