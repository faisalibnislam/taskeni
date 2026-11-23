package app.taskeni.android.feature.signin

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.TaskeniCard
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.Tone
import app.taskeni.android.session.WorkspaceChoice

// ---- Email: sign in, create account, reset password ----

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun EmailPage(state: SignInUiState, actions: SignInActions) {
    val mode = state.emailMode ?: EmailMode.SignIn
    var name by rememberSaveable { mutableStateOf("") }
    var email by rememberSaveable { mutableStateOf("") }
    // Passwords and codes stay in memory only (never in saved state).
    var password by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    val nameFocus = remember { FocusRequester() }
    val emailFocus = remember { FocusRequester() }
    val passwordFocus = remember { FocusRequester() }
    val codeFocus = remember { FocusRequester() }
    val focus = LocalFocusManager.current

    val canSubmit = SignInRules.canSubmit(mode, name, email, password, code, state.busy)
    fun submit() {
        if (!canSubmit) return
        focus.clearFocus()
        when (mode) {
            EmailMode.SignIn -> actions.onSignIn(email, password)
            EmailMode.SignUp -> actions.onSignUp(name, email, password)
            EmailMode.Forgot -> actions.onRequestReset(email)
            EmailMode.ResetCode -> actions.onReset(email, code, password)
        }
    }
    fun switchTo(next: EmailMode) {
        password = ""
        actions.onSetMode(next)
    }

    LaunchedEffect(mode) {
        if (mode == EmailMode.ResetCode) password = ""
        runCatching {
            when (mode) {
                EmailMode.SignUp -> nameFocus.requestFocus()
                EmailMode.ResetCode -> codeFocus.requestFocus()
                else -> emailFocus.requestFocus()
            }
        }
    }

    val title = when (mode) {
        EmailMode.SignIn -> "Sign in"
        EmailMode.SignUp -> "Create account"
        EmailMode.Forgot, EmailMode.ResetCode -> "Reset password"
    }
    StepScaffold(title = title, onClose = actions.onCloseEmail, closeEnabled = !state.busy) {
        if (mode == EmailMode.SignUp) {
            Field(
                value = name, onValueChange = { name = it }, label = "Your name",
                modifier = Modifier.focusRequester(nameFocus).semantics { contentType = ContentType.PersonFullName },
                keyboard = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Next),
                onIme = { emailFocus.requestFocus() },
                enabled = !state.busy,
            )
        }
        if (mode != EmailMode.ResetCode) {
            Field(
                value = email, onValueChange = { email = it.trim() }, label = "Email",
                modifier = Modifier.focusRequester(emailFocus).semantics { contentType = ContentType.EmailAddress + ContentType.Username },
                keyboard = KeyboardOptions(keyboardType = KeyboardType.Email, autoCorrectEnabled = false, imeAction = if (mode == EmailMode.Forgot) ImeAction.Send else ImeAction.Next),
                onIme = { if (mode == EmailMode.Forgot) submit() else passwordFocus.requestFocus() },
                enabled = !state.busy,
            )
        }
        if (mode == EmailMode.ResetCode) {
            Field(
                value = code, onValueChange = { v -> code = v.filter { it.isLetterOrDigit() }.take(12) }, label = "8-digit code",
                modifier = Modifier.focusRequester(codeFocus).semantics { contentType = ContentType.SmsOtpCode },
                keyboard = KeyboardOptions(keyboardType = KeyboardType.NumberPassword, imeAction = ImeAction.Next),
                onIme = { passwordFocus.requestFocus() },
                monospace = true,
                enabled = !state.busy,
            )
        }
        if (mode != EmailMode.Forgot) {
            PasswordField(
                value = password, onValueChange = { password = it },
                label = if (mode == EmailMode.ResetCode) "New password" else "Password",
                modifier = Modifier
                    .focusRequester(passwordFocus)
                    .semantics { contentType = if (mode == EmailMode.SignIn) ContentType.Password else ContentType.NewPassword },
                onGo = { submit() },
                enabled = !state.busy,
            )
        }
        val footer = when (mode) {
            EmailMode.SignUp -> "8 or more characters, with at least one letter and one number. We'll email you to confirm your address."
            EmailMode.Forgot -> "We'll email you an 8-digit code."
            EmailMode.ResetCode -> "Enter the code we sent to $email. Your other devices will be signed out."
            EmailMode.SignIn -> null
        }
        footer?.let { Footer(it) }
        state.error?.let { InlineError(it) }
        Spacer(Modifier.heightIn(min = 4.dp))
        SubmitButton(
            text = when (mode) {
                EmailMode.SignIn -> "Sign in"
                EmailMode.SignUp -> "Create account"
                EmailMode.Forgot -> "Send code"
                EmailMode.ResetCode -> "Set password and sign in"
            },
            enabled = canSubmit,
            busy = state.busy,
            onClick = ::submit,
        )
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            when (mode) {
                EmailMode.SignIn -> {
                    LinkButton("Forgot your password?", !state.busy) { switchTo(EmailMode.Forgot) }
                    LinkButton("New to Taskeni? Create an account", !state.busy) { switchTo(EmailMode.SignUp) }
                }
                EmailMode.SignUp -> LinkButton("Already have an account? Sign in", !state.busy) { switchTo(EmailMode.SignIn) }
                EmailMode.Forgot, EmailMode.ResetCode -> LinkButton("Back to sign in", !state.busy) { switchTo(EmailMode.SignIn) }
            }
        }
    }
}

// ---- After signing in: the two-step code, choosing or creating the workspace ----

@Composable
internal fun NextStepPage(state: SignInUiState, actions: SignInActions) {
    when (val step = state.step) {
        is SignInStep.SecondStep -> SecondStepPage(step.email, state, actions)
        is SignInStep.ChooseWorkspace -> ChooseWorkspacePage(step, state, actions)
        is SignInStep.CreateWorkspace -> CreateWorkspacePage(step.name, state, actions)
        else -> Unit
    }
}

@Composable
private fun SecondStepPage(email: String, state: SignInUiState, actions: SignInActions) {
    var code by remember { mutableStateOf("") }
    val codeFocus = remember { FocusRequester() }
    LaunchedEffect(Unit) { runCatching { codeFocus.requestFocus() } }
    // A failed code is cleared so the next one can be typed straight away.
    LaunchedEffect(state.error) { if (state.error != null) code = "" }
    StepScaffold(title = "Two-step verification", onClose = actions.onCancelSteps, closeEnabled = !state.busy) {
        Field(
            value = code,
            onValueChange = { v ->
                val next = v.filter { it.isLetterOrDigit() || it == '-' }.take(16)
                code = next
                if (SignInRules.autoSubmitsCode(next) && !state.busy) actions.onVerify(next)
            },
            label = "6-digit code or backup code",
            modifier = Modifier.focusRequester(codeFocus).semantics { contentType = ContentType.SmsOtpCode },
            keyboard = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false, imeAction = ImeAction.Go),
            onIme = { actions.onVerify(code) },
            monospace = true,
            enabled = !state.busy,
        )
        Footer("Enter the code from your authenticator app for $email. No app? Use one of your backup codes.")
        state.error?.let { InlineError(it) }
        SubmitButton("Continue", enabled = code.trim().length >= 6 && !state.busy, busy = state.busy) { actions.onVerify(code) }
    }
}

@Composable
private fun ChooseWorkspacePage(step: SignInStep.ChooseWorkspace, state: SignInUiState, actions: SignInActions) {
    StepScaffold(title = "Choose workspace", onClose = actions.onCancelSteps, closeEnabled = !state.busy) {
        Text(
            "Open which workspace?",
            style = MaterialTheme.typography.titleSmall,
            color = TaskeniTheme.colors.secondary,
            modifier = Modifier.padding(horizontal = 4.dp).semantics { heading() },
        )
        TaskeniCard(Modifier.fillMaxWidth()) {
            Column {
                step.workspaces.forEach { ws ->
                    val current = ws.id == step.current
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = 64.dp)
                            .clickable(enabled = !state.busy, role = Role.Button) { actions.onChoose(ws) }
                            .semantics(mergeDescendants = true) {
                                selected = current
                                if (current) stateDescription = "Last used"
                            }
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        WorkspaceTile(ws.name, ws.icon, ws.id)
                        Spacer(Modifier.width(14.dp))
                        Text(ws.name, style = MaterialTheme.typography.bodyLarge, color = TaskeniTheme.colors.ink, modifier = Modifier.weight(1f))
                        if (current) {
                            Text("Last used", style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary)
                        }
                        Spacer(Modifier.width(8.dp))
                        LucideIcon("chevron-right", null, tint = TaskeniTheme.colors.tertiary, size = 18.dp)
                    }
                }
            }
        }
        Footer("You can switch any time in Settings › Workspace.")
        state.error?.let { InlineError(it) }
    }
}

@Composable
private fun CreateWorkspacePage(name: String, state: SignInUiState, actions: SignInActions) {
    var workspace by rememberSaveable(name) { mutableStateOf(SignInRules.suggestedWorkspace(name)) }
    val zone = remember { DeviceNames.timezone() }
    StepScaffold(title = "New workspace", onClose = actions.onCancelSteps, closeEnabled = !state.busy) {
        Text(
            SignInRules.firstName(name)?.let { "Welcome, $it" } ?: "Welcome to Taskeni",
            style = MaterialTheme.typography.headlineSmall,
            color = TaskeniTheme.colors.ink,
            modifier = Modifier.semantics { heading() },
        )
        Field(
            value = workspace, onValueChange = { workspace = it }, label = "Workspace name",
            keyboard = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
            onIme = { if (workspace.isNotBlank()) actions.onCreateWorkspace(workspace) },
            enabled = !state.busy,
        )
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 4.dp).semantics(mergeDescendants = true) {},
            verticalAlignment = Alignment.CenterVertically,
        ) {
            LucideIcon("globe", null, tint = TaskeniTheme.colors.secondary, size = 18.dp)
            Spacer(Modifier.width(10.dp))
            Text("Time zone", style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary, modifier = Modifier.weight(1f))
            Text(zone.replace('_', ' '), style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.ink)
        }
        Footer("A workspace holds your team's boards. You can invite people once it's made.")
        state.error?.let { InlineError(it) }
        SubmitButton("Create workspace", enabled = workspace.isNotBlank() && !state.busy, busy = state.busy) { actions.onCreateWorkspace(workspace) }
    }
}

// ---- Parts ----

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun StepScaffold(title: String, onClose: () -> Unit, closeEnabled: Boolean, content: @Composable ColumnScope.() -> Unit) {
    Scaffold(
        containerColor = TaskeniTheme.colors.page,
        topBar = {
            TopAppBar(
                title = { Text(title) },
                navigationIcon = {
                    IconButton(onClick = onClose, enabled = closeEnabled) { LucideIcon("x", "Cancel") }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = TaskeniTheme.colors.page),
            )
        },
    ) { padding ->
        Box(Modifier.fillMaxSize().padding(padding).imePadding(), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = 480.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(PaddingValues(horizontal = 20.dp, vertical = 12.dp))
                    .animateContentSize(),
                verticalArrangement = Arrangement.spacedBy(14.dp),
                content = content,
            )
        }
    }
}

@Composable
private fun Field(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    keyboard: KeyboardOptions = KeyboardOptions.Default,
    onIme: () -> Unit = {},
    monospace: Boolean = false,
    enabled: Boolean = true,
) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        modifier = modifier.fillMaxWidth(),
        singleLine = true,
        enabled = enabled,
        keyboardOptions = keyboard,
        keyboardActions = KeyboardActions(onAny = { onIme() }),
        textStyle = if (monospace) MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Monospace) else MaterialTheme.typography.bodyLarge,
        shape = RoundedCornerShape(16.dp),
    )
}

@Composable
private fun PasswordField(value: String, onValueChange: (String) -> Unit, label: String, modifier: Modifier, onGo: () -> Unit, enabled: Boolean) {
    var visible by remember { mutableStateOf(false) }
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        modifier = modifier.fillMaxWidth(),
        singleLine = true,
        enabled = enabled,
        visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false, imeAction = ImeAction.Go),
        keyboardActions = KeyboardActions(onAny = { onGo() }),
        trailingIcon = {
            IconButton(onClick = { visible = !visible }) {
                LucideIcon("eye", if (visible) "Hide password" else "Show password", tint = if (visible) TaskeniTheme.colors.ink else TaskeniTheme.colors.tertiary)
            }
        },
        shape = RoundedCornerShape(16.dp),
    )
}

@Composable
private fun Footer(text: String) {
    Text(text, style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary, modifier = Modifier.padding(horizontal = 4.dp))
}

@Composable
private fun InlineError(text: String) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(TaskeniTheme.colors.dangerFill)
            .padding(horizontal = 12.dp, vertical = 10.dp)
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Assertive },
        verticalAlignment = Alignment.Top,
    ) {
        LucideIcon("triangle-alert", null, tint = TaskeniTheme.colors.danger, size = 18.dp)
        Spacer(Modifier.width(8.dp))
        Text(text, style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.danger)
    }
}

@Composable
private fun SubmitButton(text: String, enabled: Boolean, busy: Boolean, onClick: () -> Unit) {
    Button(onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp)) {
        if (busy) {
            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = MaterialTheme.colorScheme.onPrimary)
            Spacer(Modifier.width(12.dp))
        }
        Text(text, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
    }
}

@Composable
private fun LinkButton(text: String, enabled: Boolean, onClick: () -> Unit) {
    TextButton(onClick = onClick, enabled = enabled, modifier = Modifier.heightIn(min = 48.dp)) {
        Text(text, textAlign = TextAlign.Center)
    }
}

/** A workspace's letter on a tone from its id. */
@Composable
internal fun WorkspaceTile(name: String, icon: String?, id: String, size: androidx.compose.ui.unit.Dp = 36.dp) {
    val tone = Tone.hashed(id, TaskeniTheme.colors.dark)
    val letter = icon?.takeIf { it.length <= 2 && it.isNotBlank() } ?: name.trim().take(1).uppercase().ifEmpty { "T" }
    Box(Modifier.size(size).clip(RoundedCornerShape(size * 0.3f)).background(tone.fill), contentAlignment = Alignment.Center) {
        Text(letter, style = MaterialTheme.typography.titleMedium, color = tone.ink, fontWeight = FontWeight.SemiBold)
    }
}
