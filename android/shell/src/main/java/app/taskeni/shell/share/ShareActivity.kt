package app.taskeni.shell.share

import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.core.content.edit
import app.taskeni.shell.DeviceStore
import app.taskeni.shell.MainActivity
import app.taskeni.shell.TaskeniApi
import app.taskeni.shell.widget.WidgetData
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * "Share → Taskeni": text or a link from any app becomes a task, without opening the web app. A
 * small dialog over the sharing app: the title (the shared subject or first line), the board
 * (remembered), Add. It calls `POST /tasks` with the device token; signed out, it offers to open
 * the app instead.
 */
class ShareActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val shared = SharedText.from(intent)
        val link = DeviceStore(this).link
        setContent {
            val dark = isSystemInDarkTheme()
            MaterialTheme(colorScheme = if (dark) DarkScheme else LightScheme) {
                if (link == null || shared == null) SignedOutDialog(shared == null) else ShareDialog(link, shared)
            }
        }
    }

    @Composable
    private fun SignedOutDialog(nothingShared: Boolean) {
        AlertDialog(
            onDismissRequest = { finish() },
            title = { Text(if (nothingShared) "Nothing to add" else "Sign in to Taskeni") },
            text = { Text(if (nothingShared) "Share some text or a link to make it a task." else "Open Taskeni and sign in once. After that, anything you share becomes a task.") },
            confirmButton = {
                if (!nothingShared) TextButton(onClick = {
                    startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    finish()
                }) { Text("Open Taskeni") }
            },
            dismissButton = { TextButton(onClick = { finish() }) { Text(if (nothingShared) "OK" else "Cancel") } },
        )
    }

    @Composable
    private fun ShareDialog(link: DeviceStore.Link, shared: SharedText) {
        val prefs = remember { getSharedPreferences("share", MODE_PRIVATE) }
        val scope = rememberCoroutineScope()
        var title by rememberSaveable { mutableStateOf(shared.title) }
        var boards by remember { mutableStateOf<List<TaskeniApi.BoardEntry>?>(null) }
        var boardId by rememberSaveable { mutableStateOf(prefs.getString("board", null)) }
        var menu by remember { mutableStateOf(false) }
        var busy by remember { mutableStateOf(false) }
        var error by remember { mutableStateOf<String?>(null) }
        val clientKey = rememberSaveable { UUID.randomUUID().toString() }

        LaunchedEffect(Unit) {
            runCatching { TaskeniApi(link).boards().boards }
                .onSuccess { list ->
                    boards = list.sortedByDescending { it.starred }
                    if (boardId == null || list.none { it.id == boardId }) boardId = boards?.firstOrNull()?.id
                }
                .onFailure { error = if (it is TaskeniApi.ApiError.SignedOut) "Sign in to Taskeni again." else "Couldn't load your boards. Check the connection." }
        }

        AlertDialog(
            onDismissRequest = { if (!busy) finish() },
            title = { Text("Add to Taskeni") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    OutlinedTextField(
                        value = title, onValueChange = { title = it }, label = { Text("Task") }, singleLine = false, maxLines = 3,
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Box {
                        OutlinedTextField(
                            value = boards?.firstOrNull { it.id == boardId }?.name ?: if (boards == null && error == null) "Loading boards…" else "",
                            onValueChange = {}, readOnly = true, label = { Text("Board") },
                            trailingIcon = { Text("▾") },
                            modifier = Modifier.fillMaxWidth(),
                        )
                        // A transparent layer over the read-only field opens the board menu.
                        Box(Modifier.matchParentSize().clickable(enabled = boards != null, onClickLabel = "Choose a board") { menu = true })
                        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            boards.orEmpty().forEach { b ->
                                DropdownMenuItem(text = { Text((if (b.starred) "★ " else "") + b.name) }, onClick = { boardId = b.id; menu = false })
                            }
                        }
                    }
                    if (shared.body != null) Text(shared.body.take(200), style = MaterialTheme.typography.bodySmall, maxLines = 3, modifier = Modifier.padding(top = 2.dp))
                    error?.let { Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall) }
                }
            },
            confirmButton = {
                TextButton(enabled = !busy && title.isNotBlank() && boardId != null, onClick = {
                    val board = boardId ?: return@TextButton
                    busy = true; error = null
                    scope.launch {
                        runCatching { TaskeniApi(link).createTask(board, title.trim().take(500), shared.body, clientKey) }
                            .onSuccess {
                                prefs.edit { putString("board", board) }
                                WidgetData.refreshSoon(this@ShareActivity)
                                Toast.makeText(this@ShareActivity, "Added ${it.key.ifBlank { "the task" }}", Toast.LENGTH_SHORT).show()
                                finish()
                            }
                            .onFailure { busy = false; error = "Couldn't add the task. Try again." }
                    }
                }) { Text(if (busy) "Adding…" else "Add") }
            },
            dismissButton = { TextButton(enabled = !busy, onClick = { finish() }) { Text("Cancel") } },
        )
    }
}

/** The task a share becomes: a title (subject, or the first line) and the full text if there's more. */
data class SharedText(val title: String, val body: String?) {
    companion object {
        fun from(intent: Intent?): SharedText? {
            if (intent?.action != Intent.ACTION_SEND) return null
            val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim().orEmpty()
            val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim().orEmpty()
            return of(subject, text)
        }

        fun of(subject: String, text: String): SharedText? {
            if (subject.isEmpty() && text.isEmpty()) return null
            val firstLine = text.lineSequence().firstOrNull { it.isNotBlank() }?.trim().orEmpty()
            val title = (subject.ifEmpty { firstLine }).take(200)
            val body = text.takeIf { it.isNotEmpty() && it != title }
            return SharedText(title, body)
        }
    }
}

/** Taskeni's own colours (dynamic colour is off, as in the apps): white or near-black panels, ink text. */
private val LightScheme = lightColorScheme(
    primary = Color(0xFF1E2120), onPrimary = Color.White,
    surface = Color.White, onSurface = Color(0xFF1E2120), onSurfaceVariant = Color(0xFF4F5652),
    surfaceContainerHigh = Color.White, surfaceContainerHighest = Color(0xFFEEF0EE), surfaceContainer = Color.White,
    outline = Color(0xFF7A817D), background = Color(0xFFEEF0EE),
)
private val DarkScheme = darkColorScheme(
    primary = Color(0xFFEEF2EF), onPrimary = Color(0xFF121514),
    surface = Color(0xFF1B1F1D), onSurface = Color(0xFFEEF2EF), onSurfaceVariant = Color(0xFFBFC6C1),
    surfaceContainerHigh = Color(0xFF1B1F1D), surfaceContainerHighest = Color(0xFF262B28), surfaceContainer = Color(0xFF1B1F1D),
    outline = Color(0xFF8A928D), background = Color(0xFF121514),
)
