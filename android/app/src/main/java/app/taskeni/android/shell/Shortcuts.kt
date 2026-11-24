package app.taskeni.android.shell

import android.view.KeyEvent
import android.view.KeyboardShortcutGroup
import android.view.KeyboardShortcutInfo

/**
 * App-wide keyboard commands (Chromebooks, desktop windows, tablets with a keyboard). One table drives
 * the handler at the shell, the activity's fallback and the system's shortcuts helper (Meta + /), so
 * what's listed is exactly what works.
 */
sealed interface ShellCommand {
    /** Ctrl+N: Quick add (on the open board when there is one). */
    data object NewTask : ShellCommand
    /** Ctrl+K or Ctrl+F: the Search tab with the field focused. */
    data object Search : ShellCommand
    /** Ctrl+1 … Ctrl+5: the navigation destinations in order. */
    data class SelectTab(val tab: Tab) : ShellCommand
    /** Ctrl+, : Settings. */
    data object Settings : ShellCommand
    /** Ctrl+R or F5: refresh everything now. */
    data object Refresh : ShellCommand
    /**
     * Escape: closes the task open beside a list (two panes). Sheets, menus and dialogs close
     * themselves. On Home's first page it's swallowed (an unused Escape means Back, which would close
     * the app); elsewhere it keeps its system meaning.
     */
    data object CloseDetail : ShellCommand
}

/** One shortcut: its helper label, key and modifiers (KeyEvent.META_* flags). */
data class ShortcutSpec(val label: String, val keyCode: Int, val modifiers: Int, val command: ShellCommand)

object Shortcuts {
    private const val CTRL = KeyEvent.META_CTRL_ON

    /** Every shortcut, in the order the helper lists them. */
    val all: List<ShortcutSpec> = buildList {
        add(ShortcutSpec("New task", KeyEvent.KEYCODE_N, CTRL, ShellCommand.NewTask))
        add(ShortcutSpec("Search", KeyEvent.KEYCODE_K, CTRL, ShellCommand.Search))
        add(ShortcutSpec("Search", KeyEvent.KEYCODE_F, CTRL, ShellCommand.Search))
        Tab.entries.forEachIndexed { i, t -> add(ShortcutSpec(t.label, KeyEvent.KEYCODE_1 + i, CTRL, ShellCommand.SelectTab(t))) }
        add(ShortcutSpec("Settings", KeyEvent.KEYCODE_COMMA, CTRL, ShellCommand.Settings))
        add(ShortcutSpec("Refresh", KeyEvent.KEYCODE_R, CTRL, ShellCommand.Refresh))
        add(ShortcutSpec("Refresh", KeyEvent.KEYCODE_F5, 0, ShellCommand.Refresh))
        add(ShortcutSpec("Close the open task", KeyEvent.KEYCODE_ESCAPE, 0, ShellCommand.CloseDetail))
    }

    /**
     * The command for a key press, or null. Only the first press counts (held keys don't repeat a
     * command), and the modifiers must match exactly (Ctrl+Shift+N isn't Ctrl+N).
     */
    fun match(keyCode: Int, metaState: Int, repeatCount: Int = 0): ShellCommand? {
        if (repeatCount > 0) return null
        val mods = (if (metaState and KeyEvent.META_CTRL_ON != 0) CTRL else 0) or
            (if (metaState and KeyEvent.META_SHIFT_ON != 0) KeyEvent.META_SHIFT_ON else 0) or
            (if (metaState and KeyEvent.META_ALT_ON != 0) KeyEvent.META_ALT_ON else 0) or
            (if (metaState and KeyEvent.META_META_ON != 0) KeyEvent.META_META_ON else 0)
        return all.firstOrNull { it.keyCode == keyCode && it.modifiers == mods }?.command
    }

    /** For `Activity.onProvideKeyboardShortcuts`. */
    /**
     * Shortcuts the screens handle themselves (boards, the task page, Quick add), listed in the system
     * shortcuts helper so people can find them. Display only: each screen owns its key handling.
     */
    fun screenGroup(): KeyboardShortcutGroup {
        val shift = KeyEvent.META_SHIFT_ON
        val info = { label: String, key: Int, mods: Int -> KeyboardShortcutInfo(label, key, mods) }
        return KeyboardShortcutGroup(
            "Boards and tasks",
            listOf(
                info("Board view", KeyEvent.KEYCODE_1, CTRL or shift),
                info("List view", KeyEvent.KEYCODE_2, CTRL or shift),
                info("Calendar view", KeyEvent.KEYCODE_3, CTRL or shift),
                info("Previous month (Calendar)", KeyEvent.KEYCODE_PAGE_UP, 0),
                info("Next month (Calendar)", KeyEvent.KEYCODE_PAGE_DOWN, 0),
                info("Move card to the previous list", KeyEvent.KEYCODE_DPAD_LEFT, CTRL or shift),
                info("Move card to the next list", KeyEvent.KEYCODE_DPAD_RIGHT, CTRL or shift),
                info("Move card up", KeyEvent.KEYCODE_DPAD_UP, CTRL or shift),
                info("Move card down", KeyEvent.KEYCODE_DPAD_DOWN, CTRL or shift),
                info("Card or task menu", KeyEvent.KEYCODE_F10, shift),
                info("Send comment, save, create task", KeyEvent.KEYCODE_ENTER, CTRL),
            ),
        )
    }

    fun helperGroup(): KeyboardShortcutGroup =
        KeyboardShortcutGroup("Taskeni", all.map { KeyboardShortcutInfo(it.label, it.keyCode, it.modifiers) })
}

/**
 * Hands key presses that reached the activity (nothing in the window had focus, so Compose never saw
 * them) to the shell. The shell sets [handler] while it's on screen; the answer says whether the key was
 * used, so unused keys keep their system meaning (an unused Escape still means Back).
 */
class ShellKeyRouter {
    var handler: ((ShellCommand) -> Boolean)? = null
    fun dispatch(command: ShellCommand): Boolean = handler?.invoke(command) ?: false
}
