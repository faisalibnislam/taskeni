package app.taskeni.android.feature.settings

import app.taskeni.android.data.DemoConvex
import app.taskeni.android.data.SyncOp
import app.taskeni.android.network.json
import app.taskeni.android.network.toJson
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/**
 * The sample account for demo mode (SettingsFixtures.swift): Priya Shah in "Taskeni Team", with a
 * second workspace and an invitation, so every Settings page shows something. Writes change this
 * copy only; nothing leaves the device.
 */
object SettingsDemo {
    @Volatile private var boot: JsonObject = initial()

    /** Answers `app:bootstrap` in demo mode. Safe to call more than once. */
    fun register() {
        DemoConvex.register("app:bootstrap") { boot }
    }

    fun reset() {
        boot = initial()
    }

    fun current(): JsonObject = boot

    /** Applies `sync:apply` ops to the sample account (users, the current workspace). */
    @Synchronized
    fun apply(ops: List<SyncOp>) {
        var b = boot
        for (op in ops) {
            if (op.collection != "users" || op.delete) continue
            val fields = op.fields.orEmpty()
            val users = (b["users"] as? JsonObject).orEmpty().toMutableMap()
            val user = (users[op.id] as? JsonObject).orEmpty().toMutableMap()
            val top = b.toMutableMap()
            for ((k, v) in fields) {
                when (k) {
                    "prefs" -> top["prefs"] = v.toJson()
                    "currentWorkspaceId" -> top["currentWorkspaceId"] = v.toJson()
                    else -> user[k] = v.toJson()
                }
            }
            users[op.id] = JsonObject(user)
            top["users"] = JsonObject(users)
            b = JsonObject(top)
        }
        boot = b
    }

    private fun JsonObject?.orEmpty(): Map<String, JsonElement> = this ?: emptyMap()

    private fun initial(): JsonObject {
        val now = System.currentTimeMillis().toDouble()
        val people = listOf(
            listOf("u_priya", "Priya Shah", "priya@example.com", "Marketing lead", "teal", "Europe/London"),
            listOf("u_marco", "Marco Ruiz", "marco@example.com", "Product designer", "blue", "Europe/Madrid"),
            listOf("u_dana", "Dana Fisk", "dana@example.com", "Operations", "orange", "America/New_York"),
            listOf("u_jun", "Jun Wei", "jun@example.com", "Engineer", "amber", "Asia/Singapore"),
            listOf("u_amara", "Amara Cole", "amara@example.com", "Freelance writer", "lavender", "Africa/Lagos"),
        )
        val users = people.associate { (id, name, email, title, color, tz) ->
            id to mapOf("id" to id, "name" to name, "email" to email, "title" to title, "color" to color, "timezone" to tz)
        }
        val workspaces = mapOf(
            "ws_demo" to mapOf(
                "id" to "ws_demo", "name" to "Taskeni Team", "icon" to "T", "timezone" to "Europe/London", "ownerId" to "u_priya", "plan" to "pro",
                "roles" to mapOf("u_priya" to "owner", "u_marco" to "admin", "u_dana" to "member", "u_jun" to "member", "u_amara" to "guest"),
                "memberIds" to people.map { it[0] },
            ),
            "ws_side" to mapOf(
                "id" to "ws_side", "name" to "Northlight Studio", "icon" to "N", "timezone" to "Europe/London", "ownerId" to "u_marco", "plan" to "free",
                "roles" to mapOf("u_marco" to "owner", "u_priya" to "member"), "memberIds" to listOf("u_marco", "u_priya"),
            ),
            "ws_acme" to mapOf(
                "id" to "ws_acme", "name" to "Acme Partners", "icon" to "A", "ownerId" to "u_dana", "roles" to emptyMap<String, String>(),
                "memberIds" to listOf("u_dana"), "invitedOnly" to true,
            ),
        )
        return json(
            "signedIn" to true,
            "mfaRequired" to false,
            "userId" to "u_priya",
            "users" to users,
            "workspaces" to workspaces,
            "myInvitations" to listOf(
                mapOf("id" to "inv3", "wsId" to "ws_acme", "email" to "priya@example.com", "role" to "member", "status" to "pending", "invitedBy" to "u_dana", "sentAt" to now - 5 * 3_600_000),
            ),
            "prefs" to mapOf("notify" to mapOf("assigned" to true, "mentions" to true, "comments" to false, "deadlines" to true)),
            "currentWorkspaceId" to "ws_demo",
            "onboarding" to null,
            "account" to mapOf(
                "email" to "priya@example.com", "verified" to true,
                "tfa" to mapOf("enabled" to true, "backupLeft" to 8),
                "sessionStartedAt" to now - 4 * 86_400_000, "hasPassword" to true,
            ),
        )
    }
}

private operator fun <T> List<T>.component6(): T = this[5]
