package app.taskeni.android.feature.settings

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.provider.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.app.NotificationManagerCompat
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.feature.signin.openInBrowser
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.shell.LocalNavigator
import kotlinx.coroutines.launch

/** What Settings pages can ask for. Tests pass the ones they check. */
@Immutable
data class SettingsActions(
    val onBack: () -> Unit = {},
    /** Pushes a Settings page ("profile", "security", …). */
    val onOpen: (String) -> Unit = {},
    /** Opens a page of the web app's Settings ("members", "billing", …) in a Custom Tab. */
    val onOpenWeb: (String) -> Unit = {},
    val onOpenUrl: (String) -> Unit = {},
    val onSignOut: () -> Unit = {},
    val onAppearance: (Appearance) -> Unit = {},
    val onSaveProfile: (name: String, title: String) -> Unit = { _, _ -> },
    val onNotify: (key: String, on: Boolean) -> Unit = { _, _ -> },
    val onMarkAllRead: () -> Unit = {},
    val onOpenNotificationSettings: () -> Unit = {},
    /** Asks for the notification permission in context (or opens Android's settings when it can't). */
    val onTurnOnNotifications: () -> Unit = {},
    val onSwitch: (WorkspaceInfo) -> Unit = {},
    val onChangePassword: (current: String, next: String) -> Unit = { _, _ -> },
    val onSignOutOthers: () -> Unit = {},
    val onApplyServer: (ServerConfig) -> Unit = {},
    val onRefresh: () -> Unit = {},
    val onDismissError: () -> Unit = {},
)

/** Settings' first page (pushed from the account button). */
@Composable
fun SettingsScreen(onSignOut: () -> Unit, onAppearance: (Appearance) -> Unit) {
    SettingsHost(page = null, onSignOut = onSignOut, onAppearance = onAppearance)
}

/** A Settings page ("profile", "appearance", "notifications", "workspace", "security", "advanced", …). */
@Composable
fun SettingsPageScreen(page: String, onSignOut: () -> Unit, onAppearance: (Appearance) -> Unit) {
    SettingsHost(page = page, onSignOut = onSignOut, onAppearance = onAppearance)
}

@Composable
private fun SettingsHost(page: String?, onSignOut: () -> Unit, onAppearance: (Appearance) -> Unit) {
    val vm: SettingsViewModel = hiltViewModel()
    val state by vm.state.collectAsStateWithLifecycle()
    val nav = LocalNavigator.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val notificationsAllowed = rememberNotificationsAllowed()
    val turnOnNotifications = rememberTurnOnNotifications()

    // A theme changed on the web arrives with the account: the device follows it.
    val accountTheme = state.account?.theme
    LaunchedEffect(accountTheme) {
        if (accountTheme != null && accountTheme != state.appearance) onAppearance(accountTheme)
    }

    val actions = remember(vm, nav, context, turnOnNotifications) {
        SettingsActions(
            onBack = { nav.back() },
            onOpen = { nav.openSettings(it) },
            onOpenWeb = { path -> openInBrowser(context, SettingsLinks.web(vm.state.value.server, path)) },
            onOpenUrl = { url -> openInBrowser(context, url) },
            onSignOut = onSignOut,
            onAppearance = { a ->
                onAppearance(a)
                vm.setAppearance(a)
            },
            onSaveProfile = vm::saveProfile,
            onNotify = vm::setNotify,
            onMarkAllRead = vm::markAllRead,
            onOpenNotificationSettings = { openNotificationSettings(context) },
            onTurnOnNotifications = turnOnNotifications,
            onSwitch = vm::switchWorkspace,
            onChangePassword = vm::changePassword,
            onSignOutOthers = vm::signOutOtherSessions,
            onApplyServer = { server ->
                scope.launch {
                    vm.setServer(server)
                    onSignOut()
                }
            },
            onRefresh = vm::refresh,
            onDismissError = vm::dismissError,
        )
    }
    SettingsPageContent(page, state, actions, notificationsAllowed)
}

/** Every Settings page by name; [page] null is the first page. */
@Composable
fun SettingsPageContent(page: String?, state: SettingsUiState, actions: SettingsActions, notificationsAllowed: Boolean = true) {
    when (page) {
        null, "", "root" -> SettingsContent(state, actions)
        "profile" -> ProfileContent(state, actions)
        "appearance" -> AppearanceContent(state, actions)
        "notifications" -> NotificationsContent(state, actions, notificationsAllowed)
        "workspace", "workspaces" -> WorkspacesContent(state, actions)
        "security" -> SecurityContent(state, actions)
        "password" -> PasswordContent(state, actions)
        "advanced" -> AdvancedContent(state, actions)
        else -> WebOnlyContent(page, actions)
    }
    SettingsErrorAlert(state, actions)
}

@Composable
private fun SettingsErrorAlert(state: SettingsUiState, actions: SettingsActions) {
    val (title, message) = state.work.error ?: return
    AlertDialog(
        onDismissRequest = actions.onDismissError,
        title = { Text(title) },
        text = { Text(message) },
        confirmButton = { TextButton(onClick = actions.onDismissError) { Text("OK") } },
    )
}

/** Addresses outside the app. */
object SettingsLinks {
    fun web(server: ServerConfig, path: String): String = server.appUrl.trimEnd('/') + "/settings/" + path.trimStart('/')

    const val HELP = "https://taskeni.app/help"
    const val PRIVACY = "https://taskeni.app/legal/privacy"
    const val TERMS = "https://taskeni.app/legal/terms"

    /** Settings pages that live on the web for now: page → (title, web path). */
    val webPages = mapOf(
        "members" to ("Members" to "members"),
        "plan" to ("Plan" to "billing"),
        "billing" to ("Plan" to "billing"),
        "integrations" to ("Integrations" to "integrations"),
        "developers" to ("API and agents" to "api"),
        "api" to ("API and agents" to "api"),
        "data" to ("Your data" to "data"),
        "trash" to ("Trash" to "data"),
        "import" to ("Import" to "data"),
    )
}

/** Whether Android lets Taskeni post notifications; checked again whenever the app returns. */
@Composable
private fun rememberNotificationsAllowed(): Boolean {
    val context = LocalContext.current
    var allowed by remember { mutableStateOf(NotificationManagerCompat.from(context).areNotificationsEnabled()) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        allowed = NotificationManagerCompat.from(context).areNotificationsEnabled()
    }
    return allowed
}

internal fun openNotificationSettings(context: Context) {
    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    try {
        context.startActivity(intent)
    } catch (_: ActivityNotFoundException) {
        context.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.fromParts("package", context.packageName, null))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}
