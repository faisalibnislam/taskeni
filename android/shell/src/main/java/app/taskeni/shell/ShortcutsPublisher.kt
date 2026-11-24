package app.taskeni.shell

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat

/**
 * App shortcuts (long-press the icon): the static ones are in res/xml/shortcuts.xml (New task, My
 * tasks, Notifications, Search); this adds up to [MAX_BOARDS] boards: the starred ones in sidebar
 * order, else the first boards. They target the exported MainActivity with a NAVIGATE action, so a
 * pinned shortcut keeps working after an update.
 */
object ShortcutsPublisher {
    const val MAX_BOARDS = 3

    data class Board(val id: String, val name: String)

    fun pick(boards: List<TaskeniApi.BoardEntry>): List<Board> {
        val starred = boards.filter { it.starred }
        return (starred.ifEmpty { boards }).take(MAX_BOARDS).map { Board(it.id, it.name.ifBlank { "Board" }) }
    }

    fun publishBoards(context: Context, boards: List<TaskeniApi.BoardEntry>) = publish(context, pick(boards))

    fun publish(context: Context, boards: List<Board>) {
        val shortcuts = boards.mapIndexed { i, b ->
            ShortcutInfoCompat.Builder(context, "board-${b.id}")
                .setShortLabel(b.name.take(25))
                .setLongLabel(b.name.take(45))
                .setIcon(IconCompat.createWithResource(context, R.drawable.lc_columns_3))
                .setRank(i)
                .setIntent(
                    Intent(LaunchCommand.ACTION_NAVIGATE)
                        .setComponent(ComponentName(context, MainActivity::class.java))
                        .putExtra(LaunchCommand.EXTRA_PATH, "/b/${b.id}"),
                )
                .build()
        }
        runCatching { ShortcutManagerCompat.setDynamicShortcuts(context, shortcuts) }
    }

    fun clear(context: Context) {
        runCatching { ShortcutManagerCompat.removeAllDynamicShortcuts(context) }
    }
}
