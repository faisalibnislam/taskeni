package app.taskeni.android.feature.search

import androidx.compose.runtime.Immutable
import app.taskeni.android.domain.DueStatus
import app.taskeni.android.model.BoardsEntry
import app.taskeni.android.model.TaskSummary
import java.util.Locale

/*
 * Search's rules (iOS SearchView and SearchSheet): recent searches, the places and boards a query
 * matches, and where a task matched with the words to highlight. No Compose: unit-tested.
 */

/** Where Search can take you besides a task. */
enum class PlaceKind { Home, MyTasks, Inbox, Boards, Settings, NewTask, Board }

/** A place or a board in the results ("Go to"). */
@Immutable
data class SearchPlace(
    val id: String,
    val title: String,
    val icon: String,
    val kind: PlaceKind,
    val boardIcon: String? = null,
    val colorHex: String? = null,
    val private: Boolean = false,
)

/** What a result or Enter opens. */
sealed interface SearchTarget {
    data class Task(val id: String) : SearchTarget
    data class Place(val place: SearchPlace) : SearchTarget
}

/** A task found, with where it matched and the ranges of the query's words to highlight. */
@Immutable
data class SearchResult(
    val id: String,
    val key: String,
    val title: String,
    val done: Boolean,
    val priority: String,
    val due: DueStatus,
    /** "TSK-12 · Marketing · Doing". */
    val detail: String,
    val titleHits: List<IntRange>,
    /** The description or comment text that matched, if it wasn't the title. */
    val snippet: String?,
    val snippetLabel: String?,
    val snippetIcon: String,
    val snippetHits: List<IntRange>,
)

sealed interface SearchPhase {
    data object Idle : SearchPhase
    data class Searching(val query: String) : SearchPhase
    data class Done(val query: String) : SearchPhase
    data class Failed(val query: String, val message: String) : SearchPhase
}

object SearchModel {
    /** Searches start at two characters (iOS). */
    const val MIN_LENGTH = 2
    const val MAX_RECENT = 8
    const val MAX_BOARDS = 5

    private data class AppPlace(val place: SearchPlace, val keywords: List<String>)

    private val appPlaces = listOf(
        AppPlace(SearchPlace("place.newTask", "New task", "plus", PlaceKind.NewTask), listOf("add", "create", "task")),
        AppPlace(SearchPlace("place.myTasks", "My tasks", "circle-check", PlaceKind.MyTasks), listOf("mine", "assigned", "tasks")),
        AppPlace(SearchPlace("place.inbox", "Inbox", "inbox", PlaceKind.Inbox), listOf("notifications", "mentions", "updates")),
        AppPlace(SearchPlace("place.boards", "Boards", "layout-grid", PlaceKind.Boards), listOf("projects")),
        AppPlace(SearchPlace("place.home", "Home", "house", PlaceKind.Home), listOf("today", "dashboard")),
        AppPlace(SearchPlace("place.settings", "Settings", "settings", PlaceKind.Settings), listOf("preferences", "account", "profile", "appearance")),
    )

    fun words(query: String): List<String> = query.lowercase(Locale.ROOT).split(' ', '\t', '\n').filter { it.isNotEmpty() }

    fun board(b: BoardsEntry) = SearchPlace("board.${b.id}", b.name, "columns-3", PlaceKind.Board, b.icon, b.colorHex, b.private)

    /** App places whose name contains the query or a keyword starts with it, then up to five boards by name. */
    fun places(query: String, boards: List<BoardsEntry>): List<SearchPlace> {
        val q = query.trim().lowercase(Locale.ROOT)
        if (q.length < MIN_LENGTH) return emptyList()
        val app = appPlaces.filter { p ->
            p.place.title.lowercase(Locale.ROOT).contains(q) || p.keywords.any { it.startsWith(q) }
        }.map { it.place }
        val matching = boards.filter { it.name.lowercase(Locale.ROOT).contains(q) }
            .sortedBy { if (it.name.lowercase(Locale.ROOT).startsWith(q)) 0 else 1 }
            .take(MAX_BOARDS)
            .map(::board)
        return app + matching
    }

    /** Keeps [query] (two or more characters) at the top, once, eight at most. */
    fun remember(recent: List<String>, query: String): List<String> {
        val q = query.trim()
        if (q.length < MIN_LENGTH) return recent
        return (listOf(q) + recent.filterNot { it.equals(q, ignoreCase = true) }).take(MAX_RECENT)
    }

    /** Where each of [words] occurs in [text] (case-insensitive), merged and in order. */
    fun hits(text: String, words: List<String>): List<IntRange> {
        if (words.isEmpty() || text.isEmpty()) return emptyList()
        val lower = text.lowercase(Locale.ROOT)
        val found = mutableListOf<IntRange>()
        for (w in words) {
            var from = 0
            while (true) {
                val i = lower.indexOf(w, from)
                if (i < 0) break
                found += i until i + w.length
                from = i + w.length
            }
        }
        if (found.isEmpty()) return emptyList()
        found.sortBy { it.first }
        val merged = mutableListOf(found.first())
        for (r in found.drop(1)) {
            val last = merged.last()
            if (r.first <= last.last + 1) merged[merged.lastIndex] = last.first..maxOf(last.last, r.last) else merged += r
        }
        return merged
    }

    fun result(t: TaskSummary, words: List<String>, today: String): SearchResult {
        val snippet = t.snippet?.trim()?.takeIf { it.isNotEmpty() && t.match != null && t.match != "title" }
        return SearchResult(
            id = t.id,
            key = t.key,
            title = t.title,
            done = t.done,
            priority = t.priority,
            due = DueStatus.of(t.dueDate, t.dueTime, t.done, today),
            detail = listOf(t.key, t.board, t.list).filter { it.isNotEmpty() }.joinToString(" · "),
            titleHits = hits(t.title, words),
            snippet = snippet,
            snippetLabel = when (t.match) {
                "comment" -> "In a comment"
                "description" -> "In the description"
                else -> null
            }?.takeIf { snippet != null },
            snippetIcon = if (t.match == "comment") "message-square" else "file-text",
            snippetHits = snippet?.let { hits(it, words) }.orEmpty(),
        )
    }
}
