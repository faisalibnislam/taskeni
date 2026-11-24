package app.taskeni.android.feature.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonGroupDefaults
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.activity.compose.LocalActivity
import androidx.compose.runtime.DisposableEffect
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import app.taskeni.android.feature.board.TipIconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.ToggleButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.Avatar
import app.taskeni.android.designsystem.EmptyState
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.TaskeniCard
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.feature.signin.WorkspaceTile
import app.taskeni.android.feature.signin.deviceKind
import app.taskeni.android.model.Person
import app.taskeni.android.network.ServerConfig

// ---- Profile ----

/** Name and job title save on their own (leaving a field, Done, leaving the page), like iOS and the web. */
@Composable
fun ProfileContent(state: SettingsUiState, actions: SettingsActions) {
    val me = state.account?.me
    var name by rememberSaveable(me?.id) { mutableStateOf(me?.name.orEmpty()) }
    var title by rememberSaveable(me?.id) { mutableStateOf(me?.title.orEmpty()) }
    val focus = LocalFocusManager.current
    val save by rememberUpdatedState { if (me != null) actions.onSaveProfile(name, title) }
    // A blank name isn't saved: the field goes back to the saved one.
    val commit = {
        if (name.isBlank() && me != null) name = me.name
        save()
    }
    DisposableEffect(Unit) { onDispose { save() } }

    SettingsPage("Profile", actions.onBack) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Avatar(me?.person ?: Person("me", state.name), size = 96.dp)
            TextButton(onClick = { actions.onOpenWeb("profile") }, modifier = Modifier.heightIn(min = 48.dp)) {
                Text("Change photo on the web")
            }
        }
        TaskeniCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it.replace("\n", "") },
                    label = { Text("Name") },
                    placeholder = { Text("Your name") },
                    singleLine = true,
                    enabled = me != null,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Next),
                    modifier = Modifier
                        .fillMaxWidth()
                        .semantics { contentType = ContentType.PersonFullName }
                        .onFocusChanged { if (!it.isFocused) commit() },
                    shape = RoundedCornerShape(16.dp),
                )
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it.replace("\n", "") },
                    label = { Text("Job title") },
                    placeholder = { Text("Design lead") },
                    singleLine = true,
                    enabled = me != null,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { focus.clearFocus(); commit() }),
                    modifier = Modifier.fillMaxWidth().onFocusChanged { if (!it.isFocused) commit() },
                    shape = RoundedCornerShape(16.dp),
                )
                OutlinedTextField(
                    value = state.email.orEmpty(),
                    onValueChange = {},
                    readOnly = true,
                    label = { Text("Email") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
                )
                me?.timezone?.let { tz ->
                    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                        Text("Time zone", style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary, modifier = Modifier.weight(1f))
                        Text(tz.replace('_', ' '), style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.ink)
                    }
                }
            }
        }
        SettingsNote("Contact support to change your email.")
    }
}

// ---- Appearance ----

private val appearanceIcons = mapOf(Appearance.System to "smartphone", Appearance.Light to "sun", Appearance.Dark to "moon")

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun AppearanceContent(state: SettingsUiState, actions: SettingsActions) {
    val kind = deviceKind()
    SettingsPage("Appearance", actions.onBack) {
        if (LocalConfiguration.current.fontScale <= 1.3f) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween)) {
                Appearance.entries.forEachIndexed { i, a ->
                    val selected = state.appearance == a
                    ToggleButton(
                        checked = selected,
                        onCheckedChange = { if (it) actions.onAppearance(a) },
                        shapes = when (i) {
                            0 -> ButtonGroupDefaults.connectedLeadingButtonShapes()
                            Appearance.entries.lastIndex -> ButtonGroupDefaults.connectedTrailingButtonShapes()
                            else -> ButtonGroupDefaults.connectedMiddleButtonShapes()
                        },
                        modifier = Modifier.weight(1f).heightIn(min = 56.dp).semantics { role = Role.RadioButton },
                    ) {
                        LucideIcon(appearanceIcons.getValue(a), null, size = 18.dp)
                        Spacer(Modifier.width(8.dp))
                        Text(a.label, maxLines = 1)
                    }
                }
            }
        } else {
            SettingsGroup(
                null,
                Appearance.entries.map { a ->
                    LinkItem(a.wire, a.label, appearanceIcons.getValue(a), if (a == Appearance.Dark) "lavender" else if (a == Appearance.Light) "yellow" else "gray",
                        checked = state.appearance == a, plain = true) { actions.onAppearance(a) }
                },
            )
        }
        SettingsNote("Automatic follows your $kind's setting. The choice is shared with Taskeni on the web.")
    }
}

// ---- Notifications ----

@Composable
fun NotificationsContent(state: SettingsUiState, actions: SettingsActions, notificationsAllowed: Boolean) {
    val kind = deviceKind()
    val account = state.account
    val colors = TaskeniTheme.colors
    SettingsPage("Notifications", actions.onBack) {
        SettingsGroup(
            "On this $kind",
            listOf(
                LinkItem(
                    "system", "Notifications for Taskeni", "bell", "red",
                    value = if (notificationsAllowed) "Allowed" else "Off",
                    valueColor = if (notificationsAllowed) colors.success else colors.danger,
                    onClick = null,
                ),
                if (notificationsAllowed) {
                    LinkItem("open", "Open notification settings", "settings", "gray", external = true, onClick = actions.onOpenNotificationSettings)
                } else {
                    LinkItem("enable", "Turn on notifications", "bell", "green", supporting = "Assignments, mentions and reminders", plain = true, onClick = actions.onTurnOnNotifications)
                },
            ),
            footer = "Push notifications on Android arrive in a coming update.",
        )
        SettingsGroup(
            "What you're told about",
            NotifyKinds.map { k ->
                ToggleItem(k.key, k.title, k.detail, checked = account?.notify(k.key) ?: true, enabled = account != null) { actions.onNotify(k.key, it) }
            },
            footer = "Applies everywhere you use Taskeni.",
        )
        SettingsGroup(
            null,
            listOf(LinkItem("read", "Mark all as read", "check", "green", enabled = state.unread > 0, plain = true, onClick = actions.onMarkAllRead)),
            footer = if (state.unread == 0) "Nothing unread." else "${state.unread} unread.",
        )
    }
}

// ---- Workspaces ----

@Composable
fun WorkspacesContent(state: SettingsUiState, actions: SettingsActions) {
    val account = state.account
    SettingsPage("Workspace", actions.onBack, refreshing = state.work.refreshing, onRefresh = actions.onRefresh) {
        if (account == null) {
            SettingsNote(state.work.loadError ?: "Loading your workspaces…")
            return@SettingsPage
        }
        val switching = state.work.switchingTo
        SettingsGroup(
            "Your workspaces",
            account.workspaces.map { ws ->
                val current = ws.id == state.workspaceId
                val people = if (ws.memberCount == 1) "1 person" else "${ws.memberCount} people"
                LinkItem(
                    ws.id, ws.name,
                    supporting = listOfNotNull(people, roleLabel(ws.roles[account.me.id])).joinToString(" · "),
                    leading = { WorkspaceTile(ws.name, ws.icon, ws.id) },
                    checked = current && switching == null,
                    busy = switching == ws.id,
                    plain = true,
                    enabled = switching == null,
                ) { if (!current) actions.onSwitch(ws) }
            },
            footer = "The app shows one workspace at a time. Tap another to switch.",
        )
        if (account.invitations > 0) {
            SettingsGroup(
                "Invitations for you",
                listOf(
                    LinkItem(
                        "invites",
                        if (account.invitations == 1) "1 invitation waiting" else "${account.invitations} invitations waiting",
                        "mail", "peach", external = true,
                    ) { actions.onOpenUrl(state.server.appUrl) },
                ),
                footer = "Join on the web for now. The workspace then shows up here.",
            )
        }
    }
}

// ---- Sign-in and security ----

@Composable
fun SecurityContent(state: SettingsUiState, actions: SettingsActions) {
    val account = state.account
    val colors = TaskeniTheme.colors
    val kind = deviceKind()
    var confirmOthers by rememberSaveable { mutableStateOf(false) }
    SettingsPage("Sign-in and security", actions.onBack) {
        if (account?.hasPassword != false) {
            SettingsGroup(
                "Password",
                listOf(LinkItem("password", "Change password", "key-round", "blue", enabled = account != null) { actions.onOpen("password") }),
                footer = "Other devices are signed out.",
            )
        }
        val on = account?.twoStep == true
        SettingsGroup(
            "Two-step verification",
            listOf(
                LinkItem("status", "Status", "shield", "green", value = if (on) "On" else "Off", valueColor = if (on) colors.success else colors.tertiary, onClick = null),
                LinkItem("manage", if (on) "Manage on the web" else "Set up an authenticator app", "smartphone", "gray", external = true) { actions.onOpenWeb("security") },
            ),
            footer = if (on) account.backupCodesLeft?.let { "$it backup codes left." } else "Setting it up happens on the web for now.",
        )
        SettingsGroup(
            "Sessions",
            listOf(LinkItem("others", "Sign out everywhere else", "log-out", "peach", enabled = account != null, plain = true) { confirmOthers = true }),
            footer = "This $kind stays signed in.",
        )
        SettingsGroup(
            null,
            listOf(LinkItem("delete", "Delete account", "trash", "red", destructive = true, external = true) { actions.onOpenWeb("security") }),
            footer = "Removes you from every workspace.",
        )
    }

    if (confirmOthers) {
        AlertDialog(
            onDismissRequest = { confirmOthers = false },
            title = { Text("Sign out everywhere else?") },
            text = { Text("The web app and your other devices will ask you to sign in again.") },
            confirmButton = {
                TextButton(onClick = { confirmOthers = false; actions.onSignOutOthers() }) { Text("Sign out other sessions", color = colors.danger) }
            },
            dismissButton = { TextButton(onClick = { confirmOthers = false }) { Text("Cancel") } },
        )
    }
}

/** Rules for changing the password (ChangePasswordSheet). */
object PasswordRules {
    fun canUpdate(current: String, next: String, again: String) = current.isNotEmpty() && next.length >= 8 && next == again

    fun hint(next: String, again: String): Pair<String, Boolean> =
        if (again.isNotEmpty() && next != again) "The new passwords don't match." to true
        else "8 or more characters, with at least one letter and one number." to false
}

/** Settings › Sign-in and security › Change password (ChangePasswordSheet). Other devices are signed out. */
@Composable
fun PasswordContent(state: SettingsUiState, actions: SettingsActions) {
    // In memory only (never in saved state), but kept across rotation and resizing.
    val draft = rememberPasswordDraft()
    var current by draft::current
    var next by draft::next
    var again by draft::again
    val saving = state.work.savingPassword
    val ok = PasswordRules.canUpdate(current, next, again) && !saving
    val (hint, bad) = PasswordRules.hint(next, again)
    LaunchedEffect(state.work.passwordChanged) { if (state.work.passwordChanged) actions.onBack() }
    SettingsPage("Change password", actions.onBack) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SecretField(current, { current = it }, "Current password", ContentType.Password, ImeAction.Next, saving)
            SecretField(next, { next = it }, "New password", ContentType.NewPassword, ImeAction.Next, saving)
            SecretField(again, { again = it }, "Confirm new password", ContentType.NewPassword, ImeAction.Done, saving) { if (ok) actions.onChangePassword(current, next) }
            Text(
                hint,
                style = MaterialTheme.typography.bodyMedium,
                color = if (bad) TaskeniTheme.colors.danger else TaskeniTheme.colors.secondary,
                modifier = Modifier.padding(horizontal = 16.dp),
            )
            Button(onClick = { actions.onChangePassword(current, next) }, enabled = ok, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp)) {
                Text(if (saving) "Updating…" else "Update password")
            }
            SettingsNote("Other devices are signed out.")
        }
    }
}

/** The Change password fields: a view model, so they live in memory only and survive configuration changes. */
internal class PasswordDraft : ViewModel() {
    var current by mutableStateOf("")
    var next by mutableStateOf("")
    var again by mutableStateOf("")
    fun clear() {
        current = ""
        next = ""
        again = ""
    }
}

@Composable
private fun rememberPasswordDraft(): PasswordDraft {
    val draft: PasswordDraft = viewModel(key = "settings-password")
    val activity = LocalActivity.current
    DisposableEffect(draft) {
        onDispose { if (activity?.isChangingConfigurations != true) draft.clear() }
    }
    return draft
}

@Composable
private fun SecretField(value: String, onChange: (String) -> Unit, label: String, type: ContentType, ime: ImeAction, saving: Boolean, onDone: () -> Unit = {}) {
    var visible by rememberSaveable { mutableStateOf(false) }
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        label = { Text(label) },
        singleLine = true,
        enabled = !saving,
        visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false, imeAction = ime),
        keyboardActions = KeyboardActions(onDone = { onDone() }),
        trailingIcon = {
            TipIconButton(if (visible) "Hide password" else "Show password", onClick = { visible = !visible }) {
                LucideIcon("eye", if (visible) "Hide password" else "Show password", tint = if (visible) TaskeniTheme.colors.ink else TaskeniTheme.colors.tertiary)
            }
        },
        modifier = Modifier.fillMaxWidth().semantics { contentType = type },
        shape = RoundedCornerShape(16.dp),
    )
}

// ---- Advanced: the server ----

/** Checks the custom server's addresses (`ServerConfig.parseBaseURL` on iOS). */
object ServerRules {
    fun parse(mode: ServerConfig.Mode, appUrl: String, apiUrl: String): ServerConfig? = when (mode) {
        ServerConfig.Mode.Production -> ServerConfig.Production
        ServerConfig.Mode.Local -> ServerConfig.Local
        ServerConfig.Mode.Custom -> {
            val app = appUrl.trim()
            val api = apiUrl.trim()
            val looksOk = listOf(app, api).all { (it.startsWith("https://") || it.startsWith("http://")) && it.substringAfter("://").isNotBlank() }
            if (!looksOk) null else runCatching { ServerConfig.custom(api, app) }.getOrNull()
        }
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun AdvancedContent(state: SettingsUiState, actions: SettingsActions) {
    var mode by rememberSaveable { mutableStateOf(state.server.mode) }
    var appUrl by rememberSaveable { mutableStateOf(if (state.server.mode == ServerConfig.Mode.Custom) state.server.appUrl else "") }
    var apiUrl by rememberSaveable { mutableStateOf(if (state.server.mode == ServerConfig.Mode.Custom) state.server.apiUrl else "") }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    // Saved as a flag: the server to confirm comes back from the saved fields after rotation.
    var confirming by rememberSaveable { mutableStateOf(false) }
    val confirm = if (confirming) ServerRules.parse(mode, appUrl, apiUrl) else null
    val modes = ServerConfig.Mode.entries
    SettingsPage("Advanced", actions.onBack) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Server", style = MaterialTheme.typography.titleSmall, color = TaskeniTheme.colors.secondary, modifier = Modifier.padding(horizontal = 16.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween)) {
                modes.forEachIndexed { i, m ->
                    ToggleButton(
                        checked = mode == m,
                        onCheckedChange = { if (it) { mode = m; error = null } },
                        shapes = when (i) {
                            0 -> ButtonGroupDefaults.connectedLeadingButtonShapes()
                            modes.lastIndex -> ButtonGroupDefaults.connectedTrailingButtonShapes()
                            else -> ButtonGroupDefaults.connectedMiddleButtonShapes()
                        },
                        modifier = Modifier.weight(1f).heightIn(min = 48.dp).semantics { role = Role.RadioButton },
                    ) { Text(if (m == ServerConfig.Mode.Local) "Local dev" else m.name, maxLines = 1) }
                }
            }
            if (mode == ServerConfig.Mode.Custom) {
                OutlinedTextField(
                    value = appUrl, onValueChange = { appUrl = it.trim() }, label = { Text("Web app URL") }, placeholder = { Text("https://app.example.com") },
                    singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, autoCorrectEnabled = false, imeAction = ImeAction.Next),
                    modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(16.dp),
                )
                OutlinedTextField(
                    value = apiUrl, onValueChange = { apiUrl = it.trim() }, label = { Text("API site URL") }, placeholder = { Text("https://…convex.site") },
                    singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, autoCorrectEnabled = false, imeAction = ImeAction.Done),
                    modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(16.dp),
                )
            } else {
                val shown = if (mode == ServerConfig.Mode.Local) ServerConfig.Local else ServerConfig.Production
                SettingsGroup(null, listOf(LinkItem("web", "Web app", "globe", "gray", value = shown.appUrl, onClick = null)))
            }
            error?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.danger, modifier = Modifier.padding(horizontal = 16.dp)) }
            SettingsNote(
                when (mode) {
                    ServerConfig.Mode.Local -> "Local dev: http://10.0.2.2:3100 and the Convex site at http://10.0.2.2:3213 (the emulator's view of this computer)."
                    ServerConfig.Mode.Production -> "Production API site: https://intent-heron-742.convex.site"
                    ServerConfig.Mode.Custom -> "The web app and its Convex site (…convex.site). Changing the server signs you out on this device."
                },
            )
            Button(
                onClick = {
                    val parsed = ServerRules.parse(mode, appUrl, apiUrl)
                    when {
                        parsed == null -> error = "Enter both URLs, like https://app.example.com."
                        parsed == state.server -> error = null
                        else -> { error = null; confirming = true }
                    }
                },
                modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
            ) { Text("Apply") }
        }
    }
    confirm?.let { server ->
        AlertDialog(
            onDismissRequest = { confirming = false },
            title = { Text("Switch to ${server.label}?") },
            text = { Text("You'll be signed out on this device, then sign in on ${server.appUrl.substringAfter("://")}.") },
            confirmButton = { TextButton(onClick = { confirming = false; actions.onApplyServer(server) }) { Text("Switch and sign out") } },
            dismissButton = { TextButton(onClick = { confirming = false }) { Text("Cancel") } },
        )
    }
}

// ---- Pages that live on the web for now ----

@Composable
fun WebOnlyContent(page: String, actions: SettingsActions) {
    val (title, path) = SettingsLinks.webPages[page] ?: ("Settings" to page)
    SettingsPage(title, actions.onBack) {
        TaskeniCard(Modifier.fillMaxWidth()) {
            EmptyState(
                icon = "globe",
                title = "$title is on the web for now",
                message = "Open Taskeni on the web to see and change it. It comes to the app in a later update.",
                action = { Button(onClick = { actions.onOpenWeb(path) }) { Text("Open on the web") } },
            )
        }
    }
}
