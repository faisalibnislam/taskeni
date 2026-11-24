package app.taskeni.android.feature.settings

import androidx.compose.runtime.Immutable
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.model.Person
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull

/** Someone's profile (`users` in `app:bootstrap`). */
@Immutable
data class Profile(
    val id: String,
    val name: String,
    val email: String? = null,
    val title: String? = null,
    val color: String? = null,
    val avatar: String? = null,
    val timezone: String? = null,
) {
    val person: Person get() = Person(id, name, color, avatar, email = email)
}

/** A workspace this account belongs to. */
@Immutable
data class WorkspaceInfo(
    val id: String,
    val name: String,
    val icon: String? = null,
    val ownerId: String? = null,
    val plan: String? = null,
    val roles: Map<String, String> = emptyMap(),
    val memberCount: Int = 0,
)

/** What Settings shows about the account, read from `app:bootstrap` (AccountStore.swift `load`). */
@Immutable
data class AccountSnapshot(
    val me: Profile,
    /** Workspaces this account is a member of, by name. */
    val workspaces: List<WorkspaceInfo>,
    /** Invitations waiting for this account (joined on the web for now). */
    val invitations: Int,
    val email: String?,
    val twoStep: Boolean,
    val backupCodesLeft: Int?,
    /** False for Google- and Apple-only accounts (no password to change). Null when unknown. */
    val hasPassword: Boolean?,
    /** The account's preferences, written back whole (`users/<me> {prefs}`), like the web app. */
    val prefs: JsonObject,
    val currentWorkspaceId: String?,
) {
    /** The appearance stored with the account (`prefs.theme`), shared with the web app. */
    val theme: Appearance?
        get() = (prefs["theme"] as? JsonPrimitive)?.contentOrNull?.let { wire -> Appearance.entries.firstOrNull { it.wire == wire } }

    /** A notification kind is on unless the account turned it off. */
    fun notify(key: String): Boolean = ((prefs["notify"] as? JsonObject)?.get(key) as? JsonPrimitive)?.booleanOrNull ?: true

    fun role(workspaceId: String?): String? = workspaces.firstOrNull { it.id == workspaceId }?.roles?.get(me.id)
}

/** The four kinds of notification the account chooses (NotificationSettingsView.swift). */
@Immutable
data class NotifyKind(val key: String, val title: String, val detail: String)

val NotifyKinds = listOf(
    NotifyKind("assigned", "Assignments", "When someone assigns you a task."),
    NotifyKind("mentions", "Mentions", "When someone types your name in a comment."),
    NotifyKind("comments", "Comments on tasks you follow", "You follow tasks you comment on or are assigned to."),
    NotifyKind("deadlines", "Deadlines", "On the day a task assigned to you is due."),
)

/** "Owner", "Admin", "Member", "Guest". */
fun roleLabel(role: String?): String? = when (role) {
    "owner" -> "Owner"
    "admin" -> "Admin"
    "member" -> "Member"
    "guest" -> "Guest"
    else -> null
}

object AccountParser {
    /** Reads `app:bootstrap`; null when signed out, waiting for the second step, or unreadable. */
    fun parse(value: JsonElement?): AccountSnapshot? {
        val boot = value as? JsonObject ?: return null
        if (boot.bool("mfaRequired") == true) return null
        val userId = boot.text("userId") ?: return null
        val users = boot["users"] as? JsonObject ?: JsonObject(emptyMap())
        val meJson = users[userId] as? JsonObject
        val account = boot["account"] as? JsonObject
        val me = Profile(
            id = userId,
            name = meJson?.text("name").orEmpty(),
            email = meJson?.text("email") ?: account?.text("email"),
            title = meJson?.text("title"),
            color = meJson?.text("color"),
            avatar = meJson?.text("avatar"),
            timezone = meJson?.text("timezone"),
        )
        val workspaces = (boot["workspaces"] as? JsonObject)?.values.orEmpty().mapNotNull { el ->
            val w = el as? JsonObject ?: return@mapNotNull null
            if (w.bool("invitedOnly") == true) return@mapNotNull null
            val id = w.text("id") ?: return@mapNotNull null
            WorkspaceInfo(
                id = id,
                name = w.text("name") ?: "Workspace",
                icon = w.text("icon"),
                ownerId = w.text("ownerId"),
                plan = w.text("plan"),
                roles = (w["roles"] as? JsonObject)?.mapNotNull { (k, v) -> (v as? JsonPrimitive)?.contentOrNull?.let { k to it } }?.toMap().orEmpty(),
                memberCount = (w["memberIds"] as? JsonArray)?.size ?: 0,
            )
        }.sortedBy { it.name.lowercase() }
        val tfa = account?.get("tfa") as? JsonObject
        return AccountSnapshot(
            me = me,
            workspaces = workspaces,
            invitations = (boot["myInvitations"] as? JsonArray)?.size ?: 0,
            email = account?.text("email") ?: me.email,
            twoStep = tfa?.bool("enabled") == true,
            backupCodesLeft = (tfa?.get("backupLeft") as? JsonPrimitive)?.intOrNull,
            hasPassword = account?.bool("hasPassword"),
            prefs = boot["prefs"] as? JsonObject ?: JsonObject(emptyMap()),
            currentWorkspaceId = boot.text("currentWorkspaceId"),
        )
    }

    private fun JsonObject.text(key: String): String? = (get(key) as? JsonPrimitive)?.takeIf { it !is JsonNull }?.contentOrNull
    private fun JsonObject.bool(key: String): Boolean? = (get(key) as? JsonPrimitive)?.booleanOrNull
}
