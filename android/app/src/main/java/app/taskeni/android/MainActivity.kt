package app.taskeni.android

import android.content.Intent
import android.os.Bundle
import android.view.KeyEvent
import android.view.KeyboardShortcutGroup
import android.view.Menu
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import app.taskeni.android.shell.RootViewModel
import app.taskeni.android.shell.ShellKeyRouter
import app.taskeni.android.shell.Shortcuts
import app.taskeni.android.shell.TaskeniRoot
import dagger.hilt.android.AndroidEntryPoint

/**
 * The only activity. It is recreated on rotation, folding and window resizes like any other (no
 * `configChanges`): the shell keeps its back stacks, tab and sheets in saved state, and RootViewModel
 * outlives the recreation.
 */
@AndroidEntryPoint
class MainActivity : ComponentActivity() {
    private val vm: RootViewModel by viewModels()
    private val keys = ShellKeyRouter()

    override fun onCreate(savedInstanceState: Bundle?) {
        val splash = installSplashScreen()
        super.onCreate(savedInstanceState)
        // The session loads off the main thread (Keystore and DataStore); the splash covers it.
        splash.setKeepOnScreenCondition { !vm.session.value.loaded }
        enableEdgeToEdge()
        // The bottom bar draws its own colour under the gesture/3-button area; no system scrim.
        window.isNavigationBarContrastEnforced = false
        // Only a fresh launch reads the intent: after recreation or process death it was already handled.
        if (savedInstanceState == null) vm.handle(intent)
        setContent { TaskeniRoot(vm, keys) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        vm.handle(intent)
    }

    /**
     * Shortcuts when nothing in the window has focus (Compose only sees keys on the focus path; with
     * focus inside the shell, its own handler runs first and these never arrive).
     */
    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        val command = Shortcuts.match(keyCode, event.metaState, event.repeatCount)
        if (command != null && keys.dispatch(command)) return true
        return super.onKeyDown(keyCode, event)
    }

    /** Lists Taskeni's shortcuts in the system's keyboard shortcuts helper (Meta + /). */
    override fun onProvideKeyboardShortcuts(data: MutableList<KeyboardShortcutGroup>, menu: Menu?, deviceId: Int) {
        data.add(Shortcuts.helperGroup())
        data.add(Shortcuts.screenGroup())
        super.onProvideKeyboardShortcuts(data, menu, deviceId)
    }
}
