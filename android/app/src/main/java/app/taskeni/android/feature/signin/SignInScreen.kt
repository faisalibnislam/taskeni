package app.taskeni.android.feature.signin

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.graphics.graphicsLayer
import androidx.navigationevent.NavigationEvent
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.NavigationEventTransitionState
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.taskeni.android.R
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.TaskeniCard
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.designsystem.Tone
import app.taskeni.android.session.WorkspaceChoice
import app.taskeni.android.shell.isWide

/** What the sign-in screen can ask for. Tests pass the ones they check. */
@Immutable
data class SignInActions(
    val onGoogle: () -> Unit = {},
    val onApple: () -> Unit = {},
    val onEmail: (EmailMode) -> Unit = {},
    val onSetMode: (EmailMode) -> Unit = {},
    val onCloseEmail: () -> Unit = {},
    val onSignIn: (email: String, password: String) -> Unit = { _, _ -> },
    val onSignUp: (name: String, email: String, password: String) -> Unit = { _, _, _ -> },
    val onRequestReset: (email: String) -> Unit = {},
    val onReset: (email: String, code: String, password: String) -> Unit = { _, _, _ -> },
    val onVerify: (code: String) -> Unit = {},
    val onChoose: (WorkspaceChoice) -> Unit = {},
    val onCreateWorkspace: (name: String) -> Unit = {},
    val onCancelSteps: () -> Unit = {},
    val onCancelBrowser: () -> Unit = {},
    val onDismissError: () -> Unit = {},
    val onDemo: () -> Unit = {},
)

/** Signed out: the welcome page, the email page and the steps after signing in. */
@Composable
fun SignInScreen() {
    val vm: SignInViewModel = hiltViewModel()
    val state by vm.state.collectAsStateWithLifecycle()
    val context = LocalContext.current
    LaunchedEffect(vm) {
        vm.openUrl.collect { url -> if (!openInBrowser(context, url)) vm.browserFailed() }
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { vm.onResumed() }
    val actions = remember(vm) {
        SignInActions(
            onGoogle = { vm.oauth("google") },
            onApple = { vm.oauth("apple") },
            onEmail = vm::openEmail,
            onSetMode = vm::setMode,
            onCloseEmail = vm::closeEmail,
            onSignIn = vm::signIn,
            onSignUp = vm::signUp,
            onRequestReset = vm::requestReset,
            onReset = vm::reset,
            onVerify = vm::verify,
            onChoose = vm::choose,
            onCreateWorkspace = { vm.createWorkspace(it) },
            onCancelSteps = vm::cancelSteps,
            onCancelBrowser = vm::cancelBrowser,
            onDismissError = vm::dismissError,
            onDemo = vm::tryDemo,
        )
    }
    SignInContent(state, actions)
}

private enum class SignInPage { Welcome, Email, Steps }

@Composable
fun SignInContent(state: SignInUiState, actions: SignInActions, modifier: Modifier = Modifier) {
    val page = when {
        state.needsMoreSteps -> SignInPage.Steps
        state.emailMode != null -> SignInPage.Email
        else -> SignInPage.Welcome
    }
    // Back from the email page or a later step returns to the welcome page. The predictive back gesture
    // previews it: the page shrinks and fades a little with the swipe, then the system completes it.
    val back = rememberNavigationEventState(currentInfo = NavigationEventInfo.None)
    NavigationBackHandler(
        state = back,
        isBackEnabled = page != SignInPage.Welcome && !state.overlay,
        onBackCompleted = { if (page == SignInPage.Steps) actions.onCancelSteps() else actions.onCloseEmail() },
    )
    val enterSpec = MaterialTheme.motionScheme.defaultEffectsSpec<Float>()
    val exitSpec = MaterialTheme.motionScheme.fastEffectsSpec<Float>()
    Box(modifier.fillMaxSize().background(TaskeniTheme.colors.page)) {
        AnimatedContent(
            targetState = page,
            // Under the overlay the page is neither readable by TalkBack nor tappable.
            modifier = (if (state.overlay) Modifier.clearAndSetSemantics {} else Modifier).graphicsLayer {
                // Read in draw, so the gesture doesn't recompose the page.
                val gesture = back.transitionState as? NavigationEventTransitionState.InProgress
                val p = gesture?.latestEvent?.progress ?: 0f
                val scale = 1f - 0.08f * p
                scaleX = scale
                scaleY = scale
                alpha = 1f - 0.2f * p
                val edge = if (gesture?.latestEvent?.swipeEdge == NavigationEvent.EDGE_RIGHT) -1f else 1f
                translationX = edge * 16.dp.toPx() * p
                shape = RoundedCornerShape(28.dp * p)
                clip = p > 0f
            },
            transitionSpec = { fadeIn(enterSpec) togetherWith fadeOut(exitSpec) },
            label = "signin-page",
        ) { p ->
            when (p) {
                SignInPage.Welcome -> WelcomePage(state, actions)
                SignInPage.Email -> EmailPage(state, actions)
                SignInPage.Steps -> NextStepPage(state, actions)
            }
        }
        AnimatedVisibility(state.overlay, enter = fadeIn(), exit = fadeOut()) {
            SigningInOverlay(state.provider, actions.onCancelBrowser)
        }
    }
    val error = state.error
    if (error != null && page == SignInPage.Welcome && !state.overlay) {
        AlertDialog(
            onDismissRequest = actions.onDismissError,
            title = { Text("Couldn't sign in") },
            text = { Text(error) },
            confirmButton = { TextButton(onClick = actions.onDismissError) { Text("OK") } },
        )
    }
}

// ---- Welcome ----

@Composable
private fun WelcomePage(state: SignInUiState, actions: SignInActions) {
    if (isWide()) WelcomeWide(state, actions) else WelcomeNarrow(state, actions)
}

@Composable
private fun WelcomeNarrow(state: SignInUiState, actions: SignInActions) {
    BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
        val minHeight = maxHeight
        Column(
            Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .heightIn(min = minHeight)
                .padding(horizontal = 24.dp, vertical = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.SpaceBetween,
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Spacer(Modifier.height(24.dp))
                Hero(centered = true)
                Spacer(Modifier.height(28.dp))
                Features(Modifier.widthIn(max = 420.dp))
            }
            Column(Modifier.widthIn(max = 420.dp).padding(top = 32.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                WaysIn(state, actions)
                Footnotes(state, actions)
            }
        }
    }
}

@Composable
private fun WelcomeWide(state: SignInUiState, actions: SignInActions) {
    Row(
        Modifier
            .fillMaxSize()
            .windowInsetsPadding(WindowInsets.safeDrawing)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 48.dp, vertical = 32.dp),
        horizontalArrangement = Arrangement.spacedBy(48.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f, fill = false).widthIn(max = 520.dp)) {
            Hero(centered = false)
            Spacer(Modifier.height(32.dp))
            Features()
        }
        TaskeniCard(Modifier.widthIn(min = 320.dp, max = 420.dp)) {
            Column(Modifier.padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    "Get started",
                    style = MaterialTheme.typography.titleLarge,
                    color = TaskeniTheme.colors.ink,
                    modifier = Modifier.fillMaxWidth().padding(bottom = 16.dp).semantics { heading() },
                )
                WaysIn(state, actions)
                Footnotes(state, actions)
            }
        }
    }
}

@Composable
internal fun Hero(centered: Boolean) {
    val fontScale = LocalConfiguration.current.fontScale
    val align = if (centered) Alignment.CenterHorizontally else Alignment.Start
    Column(horizontalAlignment = align, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Image(painterResource(R.drawable.ic_mark), null, Modifier.size(if (fontScale > 1.5f) 60.dp else 76.dp), colorFilter = ColorFilter.tint(TaskeniTheme.colors.ink))
        Text(
            "Taskeni",
            style = TaskeniTheme.type.bigTitle,
            color = TaskeniTheme.colors.ink,
            modifier = Modifier.semantics { heading() },
        )
        Text(
            "Your team's work, on one board everyone reads.",
            style = MaterialTheme.typography.titleLarge,
            color = TaskeniTheme.colors.secondary,
            textAlign = if (centered) TextAlign.Center else TextAlign.Start,
            modifier = Modifier.widthIn(max = 380.dp),
        )
    }
}

private data class Feature(val icon: String, val tone: String, val title: String, val body: String)

private val features = listOf(
    Feature("sun", "peach", "Your day at a glance", "What's overdue, due today, and coming up, across every board."),
    Feature("plus", "green", "Add tasks in a second", "Type “Write brief fri 3pm !high” and it's done. Works offline too."),
    Feature("layout-grid", "blue", "Every board, every view", "Board, List, Calendar, Timeline and Table, live with your team."),
    Feature("bell", "peach", "Never miss a mention", "Assignments, comments and reminders as notifications and widgets."),
)

@Composable
private fun Features(modifier: Modifier = Modifier) {
    val dark = TaskeniTheme.colors.dark
    // At very large text the titles alone keep the ways in close to the top.
    val compact = LocalConfiguration.current.fontScale > 1.5f
    Column(modifier, verticalArrangement = Arrangement.spacedBy(if (compact) 12.dp else 18.dp)) {
        features.forEach { f ->
            val tone = remember(f.tone, dark) { Tone.of(f.tone, dark) }
            Row(Modifier.semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.Top) {
                Box(Modifier.size(if (compact) 32.dp else 40.dp).clip(RoundedCornerShape(12.dp)).background(tone.fill), contentAlignment = Alignment.Center) {
                    LucideIcon(f.icon, null, tint = tone.ink, size = 20.dp)
                }
                Spacer(Modifier.width(16.dp))
                Column(Modifier.weight(1f)) {
                    Text(f.title, style = MaterialTheme.typography.titleSmall, color = TaskeniTheme.colors.ink)
                    if (!compact) Text(f.body, style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary)
                }
            }
        }
    }
}

@Composable
private fun WaysIn(state: SignInUiState, actions: SignInActions) {
    val colors = TaskeniTheme.colors
    val enabled = !state.busy
    val tall = Modifier.fillMaxWidth().heightIn(min = 56.dp)
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        OutlinedButton(
            onClick = actions.onGoogle,
            enabled = enabled,
            modifier = tall,
            colors = ButtonDefaults.outlinedButtonColors(containerColor = colors.surface, contentColor = colors.ink),
        ) {
            Image(painterResource(R.drawable.ic_google_g), null, Modifier.size(18.dp))
            Spacer(Modifier.width(10.dp))
            Text("Continue with Google", fontWeight = FontWeight.SemiBold)
        }
        Button(
            onClick = actions.onApple,
            enabled = enabled,
            modifier = tall,
            colors = ButtonDefaults.buttonColors(containerColor = colors.ink, contentColor = colors.page),
        ) {
            Icon(painterResource(R.drawable.ic_apple), null, Modifier.size(18.dp))
            Spacer(Modifier.width(10.dp))
            Text("Continue with Apple", fontWeight = FontWeight.SemiBold)
        }
        FilledTonalButton(onClick = { actions.onEmail(EmailMode.SignIn) }, enabled = enabled, modifier = tall) {
            LucideIcon("mail", null, size = 18.dp)
            Spacer(Modifier.width(10.dp))
            Text("Continue with email", fontWeight = FontWeight.SemiBold)
        }
        TextButton(onClick = { actions.onEmail(EmailMode.SignUp) }, enabled = enabled, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            Text(
                buildAnnotatedString {
                    append("New to Taskeni? ")
                    withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append("Create an account") }
                },
                color = colors.ink,
                textAlign = TextAlign.Center,
            )
        }
    }
}

@Composable
private fun Footnotes(state: SignInUiState, actions: SignInActions) {
    state.serverNote?.let {
        Text(it, style = MaterialTheme.typography.bodySmall, color = TaskeniTheme.colors.tertiary, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp))
    }
    if (state.showDemo) {
        TextButton(onClick = actions.onDemo, enabled = !state.busy, modifier = Modifier.padding(top = 4.dp)) {
            Text("Try sample data", style = MaterialTheme.typography.labelLarge, color = TaskeniTheme.colors.secondary)
        }
    }
}

// ---- Busy ----

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun SigningInOverlay(provider: String?, onCancel: () -> Unit) {
    val title = when (provider) {
        "apple" -> "Continuing with Apple"
        "google" -> "Continuing with Google"
        else -> "Signing you in"
    }
    val detail = if (provider == null) "Setting up Taskeni on this ${deviceKind()}…" else "Finish in the window that opens."
    Box(
        Modifier
            .fillMaxSize()
            .background(TaskeniTheme.colors.page)
            .pointerInput(Unit) { detectTapGestures { } },
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.padding(32.dp).widthIn(max = 420.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Image(painterResource(R.drawable.ic_mark), null, Modifier.size(56.dp), colorFilter = ColorFilter.tint(TaskeniTheme.colors.ink))
            Column(
                Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(title, style = MaterialTheme.typography.titleMedium, color = TaskeniTheme.colors.ink, textAlign = TextAlign.Center)
                Text(detail, style = MaterialTheme.typography.bodyMedium, color = TaskeniTheme.colors.secondary, textAlign = TextAlign.Center)
            }
            LoadingIndicator()
            if (provider != null) {
                TextButton(onClick = onCancel) { Text("Cancel") }
            }
        }
    }
}

/** "phone", "tablet" or "Chromebook", for "Setting up Taskeni on this phone…". */
@Composable
internal fun deviceKind(): String {
    val context = LocalContext.current
    val config = LocalConfiguration.current
    return remember(context, config.smallestScreenWidthDp) {
        when {
            context.packageManager.hasSystemFeature("android.hardware.type.pc") -> "Chromebook"
            config.smallestScreenWidthDp >= 600 -> "tablet"
            else -> "phone"
        }
    }
}
