package app.taskeni.android.shell

import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.scene.Scene
import androidx.navigation3.scene.SceneStrategy
import androidx.navigation3.scene.SceneStrategyScope

/**
 * Two panes only when the second pane has something to show. Material's list-detail strategy splits
 * the window for any list entry, which left Home, Search and a board squeezed into a narrow column beside
 * an empty pane on tablets and desktop windows. With this wrapper:
 * - a task on top of a list → list and task side by side (wide windows);
 * - Inbox and My tasks (marked [SHOWS_DETAIL] because they have a "Pick a task" placeholder) → split
 *   even before a task is picked, like a mail app;
 * - Home, Search and a board on their own → full width.
 */
class SplitWhenUseful<T : Any>(private val inner: SceneStrategy<T>) : SceneStrategy<T> {
    override fun SceneStrategyScope<T>.calculateScene(entries: List<NavEntry<T>>): Scene<T>? {
        val top = entries.lastOrNull() ?: return null
        if (top.metadata[SHOWS_DETAIL] != true) return null
        return inner.run { this@calculateScene.calculateScene(entries) }
    }

    companion object {
        /** Metadata key: this entry belongs in a two-pane layout. */
        const val SHOWS_DETAIL = "taskeni.showsDetail"
        val marker: Map<String, Any> = mapOf(SHOWS_DETAIL to true)
    }
}
