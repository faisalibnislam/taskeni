package app.taskeni.android.session

import android.util.Base64
import app.taskeni.android.network.ApiException
import app.taskeni.android.network.ConvexHttp
import app.taskeni.android.network.json
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import java.net.URLEncoder
import java.time.ZoneId

/** A Convex Auth session: a short-lived JWT plus its refresh token. */
data class AuthTokens(val token: String, val refreshToken: String?)

internal fun parseTokens(value: JsonElement): AuthTokens? {
    val tokens = (value as? JsonObject)?.get("tokens") as? JsonObject ?: return null
    val token = tokens["token"]?.jsonPrimitive?.contentOrNull ?: return null
    return AuthTokens(token, tokens["refreshToken"]?.jsonPrimitive?.contentOrNull)
}

/** Seconds since the epoch when the JWT expires, or null. */
internal fun jwtExpiry(jwt: String): Long? = runCatching {
    val payload = jwt.split(".")[1]
    val text = String(Base64.decode(payload, Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP))
    kotlinx.serialization.json.Json.parseToJsonElement(text).jsonObject["exp"]?.jsonPrimitive?.longOrNull
}.getOrNull()

/**
 * Convex calls on behalf of the linked device: trades the device token for a JWT through the `device`
 * provider, confirms the device session (marks two-factor passed), renews 60 s before expiry and
 * retries once after a signed-out reply (docs/android/api-contract.md §2, `ConvexClient.swift:144-166`).
 */
class ConvexSession(
    private val convex: ConvexHttp,
    private val store: SessionStore,
    private val clock: () -> Long = { System.currentTimeMillis() / 1000 },
) {
    private val mutex = Mutex()
    @Volatile private var jwt: String? = null
    @Volatile private var expires: Long = 0

    suspend fun query(function: String, args: JsonObject = JsonObject(emptyMap())) = call(ConvexHttp.Kind.Query, function, args)
    suspend fun mutation(function: String, args: JsonObject = JsonObject(emptyMap())) = call(ConvexHttp.Kind.Mutation, function, args)
    suspend fun action(function: String, args: JsonObject = JsonObject(emptyMap())) = call(ConvexHttp.Kind.Action, function, args)

    suspend fun call(kind: ConvexHttp.Kind, function: String, args: JsonObject): JsonElement {
        val first = ensure()
        return try {
            convex.call(kind, function, args, first)
        } catch (e: ApiException.SignedOut) {
            reset(dropRefresh = true)
            convex.call(kind, function, args, ensure())
        } catch (e: ApiException.SecondStep) {
            reset(dropRefresh = true)
            convex.call(kind, function, args, ensure())
        }
    }

    /** Forgets the current JWT (after a workspace switch or sign-out). */
    suspend fun reset(dropRefresh: Boolean) = mutex.withLock {
        jwt = null
        expires = 0
        if (dropRefresh) store.setConvexRefreshToken(null)
    }

    private suspend fun ensure(): String = mutex.withLock {
        val now = clock()
        jwt?.let { if (now < expires - 60) return@withLock it }
        val device = store.state.value.token ?: throw ApiException.SignedOut()
        val refresh = store.convexRefreshToken()
        val tokens = refresh?.let {
            runCatching { parseTokens(convex.call(ConvexHttp.Kind.Action, "auth:signIn", json("refreshToken" to it), null)) }.getOrNull()
        } ?: run {
            val t = parseTokens(
                convex.call(ConvexHttp.Kind.Action, "auth:signIn", json("provider" to "device", "params" to mapOf("token" to device)), null),
            ) ?: throw ApiException.SignedOut()
            convex.call(ConvexHttp.Kind.Mutation, "devices:confirmDeviceSession", json("token" to device), t.token)
            t
        }
        jwt = tokens.token
        expires = jwtExpiry(tokens.token) ?: (now + 15 * 60)
        store.setConvexRefreshToken(tokens.refreshToken)
        tokens.token
    }
}

/** A workspace the user can open after signing in. */
data class WorkspaceChoice(val id: String, val name: String, val icon: String?)

/** Where a sign-in stands (SignInFlow.swift `Step`). */
sealed interface SignInStage {
    data class SecondStep(val email: String) : SignInStage
    data class Ready(
        val userId: String,
        val name: String,
        val workspaces: List<WorkspaceChoice>,
        val currentWorkspaceId: String?,
        val onboarding: Boolean,
    ) : SignInStage
}

/** A browser sign-in started with Google or Apple: open [url], keep [verifier]. */
data class OAuthStart(val url: String, val verifier: String)

/**
 * The native sign-in calls (`NativeAuth.swift`). Every call here runs on a sign-in session JWT, which
 * ends once the device is linked; the app then runs on the device token.
 */
class NativeAuth(private val convex: ConvexHttp, private val appUrl: () -> String) {

    suspend fun signIn(email: String, password: String): AuthTokens =
        password(mapOf("email" to email.trim(), "password" to password, "flow" to "signIn"))

    suspend fun signUp(name: String, email: String, password: String): AuthTokens =
        password(mapOf("email" to email.trim(), "password" to password, "name" to name.trim(), "flow" to "signUp"))

    /** Emails an 8-digit code. */
    suspend fun requestReset(email: String) {
        convex.call(ConvexHttp.Kind.Action, "auth:signIn", json("provider" to "password", "params" to mapOf("email" to email.trim(), "flow" to "reset")), null)
    }

    suspend fun reset(email: String, code: String, newPassword: String): AuthTokens =
        password(mapOf("email" to email.trim(), "code" to code.trim(), "newPassword" to newPassword, "flow" to "reset-verification"))

    private suspend fun password(params: Map<String, String>): AuthTokens {
        val value = convex.call(ConvexHttp.Kind.Action, "auth:signIn", json("provider" to "password", "params" to params), null)
        return parseTokens(value) ?: throw ApiException.Rejected("That email and password don't match. Check them and try again.")
    }

    /** Google or Apple through the browser; the callback is `taskeni://auth-callback?code=…`. */
    suspend fun oauthStart(provider: String): OAuthStart {
        val value = convex.call(
            ConvexHttp.Kind.Action, "auth:signIn",
            json("provider" to provider, "params" to mapOf("redirectTo" to "/oauth/done?app=ios&path=%2Fsignin")), null,
        ).jsonObject
        val redirect = value["redirect"]?.jsonPrimitive?.contentOrNull ?: throw ApiException.Server()
        val verifier = value["verifier"]?.jsonPrimitive?.contentOrNull ?: throw ApiException.Server()
        return OAuthStart(appUrl().trimEnd('/') + "/oauth/start?u=" + strictEncode(redirect), verifier)
    }

    suspend fun oauthFinish(code: String, verifier: String): AuthTokens {
        val value = convex.call(ConvexHttp.Kind.Action, "auth:signIn", json("params" to mapOf("code" to code), "verifier" to verifier), null)
        return parseTokens(value) ?: throw ApiException.Rejected("Couldn't finish signing in. Try again.")
    }

    /** Reads who signed in and which workspaces they can open. */
    suspend fun stage(jwt: String): SignInStage {
        val boot = convex.call(ConvexHttp.Kind.Query, "app:bootstrap", JsonObject(emptyMap()), jwt).jsonObject
        if (boot["mfaRequired"]?.jsonPrimitive?.booleanOrNull == true) {
            return SignInStage.SecondStep(boot["email"]?.jsonPrimitive?.contentOrNull ?: "")
        }
        val userId = boot["userId"]?.jsonPrimitive?.contentOrNull ?: throw ApiException.SignedOut()
        val me = boot["users"]?.jsonObject?.get(userId) as? JsonObject
        val name = me?.get("name")?.jsonPrimitive?.contentOrNull ?: ""
        val workspaces = (boot["workspaces"] as? JsonObject)?.values?.mapNotNull { el ->
            val w = el as? JsonObject ?: return@mapNotNull null
            if (w["invitedOnly"]?.jsonPrimitive?.booleanOrNull == true) return@mapNotNull null
            val id = w["id"]?.jsonPrimitive?.contentOrNull ?: return@mapNotNull null
            WorkspaceChoice(id, w["name"]?.jsonPrimitive?.contentOrNull ?: "Workspace", w["icon"]?.jsonPrimitive?.contentOrNull)
        }.orEmpty().sortedBy { it.name.lowercase() }
        val current = boot["currentWorkspaceId"]?.jsonPrimitive?.contentOrNull
        val onboarding = boot["onboarding"].let { it != null && it !is kotlinx.serialization.json.JsonNull }
        return SignInStage.Ready(userId, name, workspaces, current, onboarding)
    }

    suspend fun verifySecondStep(jwt: String, code: String) {
        convex.call(ConvexHttp.Kind.Mutation, "account:verifySecondStep", json("code" to code.trim()), jwt)
    }

    /** Creates a workspace and returns its id. */
    suspend fun createWorkspace(jwt: String, name: String, timezone: String = ZoneId.systemDefault().id): String {
        val id = Ids.make("ws")
        val f = mapOf(
            "name" to name.trim(),
            "icon" to (name.trim().firstOrNull()?.uppercase() ?: "T"),
            "timezone" to timezone,
            "defaultVisibility" to "workspace",
        )
        convex.call(ConvexHttp.Kind.Mutation, "sync:apply", json("ops" to listOf(mapOf("c" to "workspaces", "id" to id, "op" to "put", "f" to f))), jwt)
        return id
    }

    /**
     * Mints the device token for [workspaceId] and ends the sign-in session. `platform` is "ios" until
     * the server accepts "android" (docs/ANDROID_NATIVE.md §8).
     */
    suspend fun link(jwt: String, workspaceId: String, deviceId: String, deviceName: String): Pair<String, String> {
        val value = convex.call(
            ConvexHttp.Kind.Mutation, "devices:link",
            json("wsId" to workspaceId, "deviceId" to deviceId, "deviceName" to deviceName, "platform" to LINK_PLATFORM), jwt,
        ).jsonObject
        val token = value["token"]?.jsonPrimitive?.contentOrNull ?: throw ApiException.Server()
        val name = value["workspaceName"]?.jsonPrimitive?.contentOrNull ?: ""
        runCatching { convex.call(ConvexHttp.Kind.Action, "auth:signOut", JsonObject(emptyMap()), jwt) }
        return token to name
    }

    companion object {
        const val LINK_PLATFORM = "ios"

        /** Percent-encodes every character that isn't a letter or digit (OAuthHandoff.swift:25-31). */
        fun strictEncode(s: String): String = buildString {
            for (b in s.toByteArray(Charsets.UTF_8)) {
                val c = b.toInt().toChar()
                if (c in 'a'..'z' || c in 'A'..'Z' || c in '0'..'9') append(c) else append("%%%02X".format(b.toInt() and 0xFF))
            }
        }

        @Suppress("unused")
        private fun formEncode(s: String) = URLEncoder.encode(s, "UTF-8")
    }
}

/** Client-generated ids: `<prefix>_<ms base36>_<uint32 base36>` (AccountStore.swift:527-531). */
object Ids {
    fun make(prefix: String): String {
        val ms = System.currentTimeMillis().toString(36)
        val rand = (java.security.SecureRandom().nextInt().toLong() and 0xFFFFFFFFL).toString(36)
        return "${prefix}_${ms}_$rand"
    }
}

@Suppress("unused")
private fun JsonPrimitive.text() = contentOrNull
