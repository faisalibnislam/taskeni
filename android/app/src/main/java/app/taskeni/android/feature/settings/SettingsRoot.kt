package app.taskeni.android.feature.settings

import app.taskeni.android.designsystem.TaskeniConfirmDialog
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedListItem
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.Avatar
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.network.ServerConfig

/** Settings' first page: who you are, then the pages, the web's pages, About and Sign out. */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun SettingsContent(state: SettingsUiState, actions: SettingsActions) {
    var showAdvanced by rememberSaveable { mutableStateOf(false) }
    var versionTaps by rememberSaveable { mutableIntStateOf(0) }
    var confirmSignOut by rememberSaveable { mutableStateOf(false) }
    val account = state.account
    val colors = TaskeniTheme.colors

    SettingsPage("Settings", actions.onBack, refreshing = state.work.refreshing, onRefresh = actions.onRefresh) {
        // Profile header
        SegmentedListItem(
            onClick = { actions.onOpen("profile") },
            shapes = ListItemDefaults.segmentedShapes(0, 1),
            colors = rowColors(),
            leadingContent = {
                val me = account?.me?.person ?: app.taskeni.android.model.Person("me", state.name)
                Avatar(me, size = if (LocalConfiguration.current.fontScale > 1.5f) 64.dp else 56.dp)
            },
            supportingContent = {
                Column {
                    state.email?.let { Text(it, color = colors.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                    val detail = listOfNotNull(state.workspaceName, state.role).joinToString(" · ")
                    if (detail.isNotEmpty()) Text(detail, color = colors.secondary)
                }
            },
        ) {
            Text(state.name, style = MaterialTheme.typography.titleLarge, color = colors.ink)
        }

        SettingsGroup(
            "Account",
            listOf(
                LinkItem("profile", "Profile", "user", "blue") { actions.onOpen("profile") },
                LinkItem("appearance", "Appearance", "palette", "lavender", value = state.appearance.label) { actions.onOpen("appearance") },
                LinkItem("notifications", "Notifications", "bell", "red") { actions.onOpen("notifications") },
                LinkItem("security", "Sign-in and security", "shield", "green") { actions.onOpen("security") },
            ),
        )

        val invitations = account?.invitations ?: 0
        SettingsGroup(
            state.workspaceName ?: "Workspace",
            listOf(
                LinkItem(
                    "workspace", "Workspace", "briefcase", "peach",
                    value = if (invitations > 0) "$invitations new" else state.workspaceName,
                    valueColor = if (invitations > 0) colors.danger else null,
                    supporting = account?.workspaces?.size?.takeIf { it > 1 }?.let { "Switch between $it workspaces" },
                ) { actions.onOpen("workspace") },
            ),
        )

        SettingsGroup(
            "More on the web",
            listOf(
                LinkItem("members", "Members", "users", "blue", external = true) { actions.onOpenWeb("members") },
                LinkItem("plan", "Plan", "sparkles", "yellow", external = true) { actions.onOpenWeb("billing") },
                LinkItem("integrations", "Integrations", "zap", "pink", external = true) { actions.onOpenWeb("integrations") },
                LinkItem("developers", "API and agents", "code", "gray", external = true) { actions.onOpenWeb("api") },
                LinkItem("data", "Your data", "database", "blue", external = true) { actions.onOpenWeb("data") },
            ),
            footer = "These open Taskeni on the web for now.",
        )

        SettingsGroup(
            "About",
            listOf(
                LinkItem(
                    "version", "Version", "tag", "gray", value = state.version, plain = true,
                    onLongClick = { showAdvanced = true }, onLongClickLabel = "Show advanced settings",
                ) {
                    versionTaps += 1
                    if (versionTaps >= 5) showAdvanced = true
                },
                LinkItem("server", "Server", "globe", "gray", value = serverText(state.server), onClick = null),
                LinkItem("help", "Help center", "info", "gray", external = true) { actions.onOpenUrl(SettingsLinks.HELP) },
                LinkItem("privacy", "Privacy policy", "lock", "gray", external = true) { actions.onOpenUrl(SettingsLinks.PRIVACY) },
                LinkItem("terms", "Terms of service", "file-text", "gray", external = true) { actions.onOpenUrl(SettingsLinks.TERMS) },
                LinkItem(
                    "operator", "Space Cherries LLC", "briefcase", "gray", supporting = "Operates Taskeni", external = true,
                ) { actions.onOpenUrl(SettingsLinks.OPERATOR) },
            ),
        )

        if (state.debug || showAdvanced) {
            SettingsGroup(
                "Advanced",
                listOf(LinkItem("advanced", "Server", "sliders-horizontal", "gray", value = state.server.label) { actions.onOpen("advanced") }),
                footer = if (state.debug) "Shown in Debug builds." else null,
            )
        }

        Column(
            Modifier.semantics {
                customActions = listOf(CustomAccessibilityAction("Show advanced settings") { showAdvanced = true; true })
            },
            verticalArrangement = Arrangement.spacedBy(0.dp),
        ) {
            SettingsGroup(
                null,
                listOf(LinkItem("signout", "Sign out", "log-out", "red", destructive = true) { confirmSignOut = true }),
                footer = if (state.demo) "You're looking at sample data. Signing out returns to the welcome page." else null,
            )
        }

        state.work.loadError?.let { SettingsNote("Couldn't load your account: $it", Modifier.padding(top = 0.dp)) }
    }

    if (confirmSignOut) {
        TaskeniConfirmDialog(
            title = "Sign out of Taskeni on this device?",
            message = "Unsent changes stay on this device.",
            confirm = "Sign out",
            destructive = true,
            onConfirm = actions.onSignOut,
            onDismiss = { confirmSignOut = false },
        )
    }
}

internal fun serverText(server: ServerConfig): String =
    if (server.mode == ServerConfig.Mode.Production) "Production" else "${server.label} (${server.appUrl.substringAfter("://").substringBefore('/')})"
