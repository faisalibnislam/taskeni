package app.taskeni.android

import android.content.Intent
import android.os.Bundle
import android.view.KeyboardShortcutGroup
import android.view.KeyboardShortcutInfo
import android.view.KeyEvent
import android.view.Menu
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import app.taskeni.android.shell.RootViewModel
import app.taskeni.android.shell.TaskeniRoot
import dagger.hilt.android.AndroidEntryPoint

@AndroidEntryPoint
class MainActivity : ComponentActivity() {
    private val vm: RootViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        val splash = installSplashScreen()
        super.onCreate(savedInstanceState)
        splash.setKeepOnScreenCondition { !vm.session.value.loaded }
        enableEdgeToEdge()
        if (savedInstanceState == null) vm.handle(intent)
        setContent { TaskeniRoot(vm) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        vm.handle(intent)
    }

    /** Lists Taskeni's shortcuts in the system's keyboard shortcuts helper (Meta + /). */
    override fun onProvideKeyboardShortcuts(data: MutableList<KeyboardShortcutGroup>, menu: Menu?, deviceId: Int) {
        data.add(
            KeyboardShortcutGroup(
                "Taskeni",
                listOf(
                    KeyboardShortcutInfo("New task", KeyEvent.KEYCODE_N, KeyEvent.META_CTRL_ON),
                    KeyboardShortcutInfo("Search", KeyEvent.KEYCODE_K, KeyEvent.META_CTRL_ON),
                    KeyboardShortcutInfo("Home", KeyEvent.KEYCODE_1, KeyEvent.META_CTRL_ON),
                    KeyboardShortcutInfo("My tasks", KeyEvent.KEYCODE_2, KeyEvent.META_CTRL_ON),
                    KeyboardShortcutInfo("Inbox", KeyEvent.KEYCODE_3, KeyEvent.META_CTRL_ON),
                    KeyboardShortcutInfo("Boards", KeyEvent.KEYCODE_4, KeyEvent.META_CTRL_ON),
                    KeyboardShortcutInfo("Settings", KeyEvent.KEYCODE_COMMA, KeyEvent.META_CTRL_ON),
                ),
            ),
        )
        super.onProvideKeyboardShortcuts(data, menu, deviceId)
    }
}
