package app.taskeni.android.feature.boards

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.HomeRepository
import app.taskeni.android.data.UserMessages
import app.taskeni.android.data.userText
import app.taskeni.android.model.BoardsData
import app.taskeni.android.model.HomeData
import app.taskeni.android.network.ApiException
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.text.Collator
import javax.inject.Inject

/** A board in the directory: Home's glance (with counts) merged with the Boards list. */
@Immutable
data class BoardItem(
    val id: String,
    val name: String,
    val icon: String? = null,
    val colorHex: String? = null,
    val private: Boolean = false,
    val starred: Boolean = false,
    val description: String? = null,
    val category: String? = null,
    val open: Int = 0,
    val done: Int = 0,
    val overdue: Int = 0,
    /** Whether the counts are known (they come from Home). */
    val hasCounts: Boolean = false,
    val starOrder: Double? = null,
) {
    /** "12 tasks · 4 done · 2 overdue" (the overdue part is coloured by the view). */
    val total: Int get() = open + done
}

@Immutable
data class BoardSection(val id: String, val title: String?, val boards: List<BoardItem>)

@Immutable
data class BoardsUiState(
    /** Something to show (cached or fresh). */
    val loaded: Boolean = false,
    val sections: List<BoardSection> = emptyList(),
    /** Boards before the search filter. */
    val count: Int = 0,
    val query: String = "",
    val refreshing: Boolean = false,
    val error: String? = null,
)

/** The directory's grouping, as iOS `BoardsDirectory`: starred first, then by category, else all by name. */
object BoardsDirectory {
    fun items(home: HomeData?, boards: BoardsData?): List<BoardItem> {
        val glances = home?.boards.orEmpty()
        val categories = home?.categories.orEmpty().associate { it.id to it.name }
        val entries = boards?.boards.orEmpty().associateBy { it.id }
        val fromHome = glances.map { g ->
            val e = entries[g.id]
            BoardItem(
                id = g.id, name = g.name, icon = g.icon ?: e?.icon, colorHex = g.colorHex ?: e?.colorHex, private = g.private,
                starred = e?.starred ?: g.starred,
                description = g.description?.trim()?.ifEmpty { null },
                category = (g.category ?: g.categoryId?.let(categories::get) ?: e?.category)?.trim()?.ifEmpty { null },
                open = g.open, done = g.done, overdue = g.overdue, hasCounts = true, starOrder = g.starOrder,
            )
        }
        val seen = glances.mapTo(HashSet()) { it.id }
        val onlyListed = boards?.boards.orEmpty().filter { it.id !in seen }.map { e ->
            BoardItem(e.id, e.name, e.icon, e.colorHex, e.private, e.starred, category = e.category?.trim()?.ifEmpty { null })
        }
        return fromHome + onlyListed
    }

    fun sections(items: List<BoardItem>, query: String): List<BoardSection> {
        val collator = Collator.getInstance().apply { strength = Collator.PRIMARY }
        val q = query.trim().lowercase()
        val shown = (if (q.isEmpty()) items else items.filter {
            it.name.lowercase().contains(q) || it.description?.lowercase()?.contains(q) == true || it.category?.lowercase()?.contains(q) == true
        }).sortedWith { a, b -> collator.compare(a.name, b.name) }
        val starred = shown.filter { it.starred }.sortedBy { it.starOrder ?: Double.MAX_VALUE }
        val rest = shown.filter { !it.starred }
        return buildList {
            if (starred.isNotEmpty()) add(BoardSection("starred", "Starred", starred))
            val categories = rest.mapNotNull { it.category }.distinct().sortedWith(collator)
            if (categories.isEmpty()) {
                if (rest.isNotEmpty()) add(BoardSection("all", if (starred.isEmpty()) null else "All boards", rest))
            } else {
                categories.forEach { c -> add(BoardSection("c-$c", c, rest.filter { it.category == c })) }
                val loose = rest.filter { it.category == null }
                if (loose.isNotEmpty()) add(BoardSection("other", "Other boards", loose))
            }
        }
    }
}

@HiltViewModel
class BoardsViewModel @Inject constructor(
    private val home: HomeRepository,
    private val directory: BoardsRepository,
    private val messages: UserMessages,
) : ViewModel() {
    private data class Local(val query: String = "", val refreshing: Boolean = false, val error: String? = null)

    private val local = MutableStateFlow(Local())

    val state: StateFlow<BoardsUiState> = combine(home.home, directory.boards, local) { h, b, l ->
        val items = BoardsDirectory.items(h, b)
        BoardsUiState(
            loaded = h != null || b != null,
            sections = BoardsDirectory.sections(items, l.query),
            count = items.size,
            query = l.query,
            refreshing = l.refreshing,
            error = if (h == null && b == null) l.error else null,
        )
    }.flowOn(Dispatchers.Default).stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), BoardsUiState())

    init {
        refresh(quietly = true)
    }

    fun setQuery(q: String) = local.update { it.copy(query = q) }

    fun refresh(quietly: Boolean = false) {
        if (local.value.refreshing) return
        viewModelScope.launch {
            if (!quietly) local.update { it.copy(refreshing = true) }
            val homeLoad = async { runCatching { home.refresh() } }
            val listLoad = async { runCatching { directory.refresh() } }
            val failure = listOf(homeLoad.await(), listLoad.await()).firstNotNullOfOrNull { it.exceptionOrNull() as? ApiException }
            local.update { it.copy(refreshing = false, error = failure?.userText()) }
            if (failure != null && !quietly && state.value.loaded) messages.error(failure)
        }
    }

    fun setStarred(id: String, starred: Boolean) {
        viewModelScope.launch {
            try {
                directory.setStarred(id, starred)
            } catch (e: ApiException) {
                messages.error(e)
            }
        }
    }
}
