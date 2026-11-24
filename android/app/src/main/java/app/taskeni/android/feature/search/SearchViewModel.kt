package app.taskeni.android.feature.search

import androidx.compose.runtime.Immutable
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.taskeni.android.data.UserMessages
import app.taskeni.android.data.userText
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.network.ApiException
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.ZoneId
import javax.inject.Inject

@Immutable
data class SearchUiState(
    val query: String = "",
    val phase: SearchPhase = SearchPhase.Idle,
    /** Tasks for the query the phase answers. */
    val results: List<SearchResult> = emptyList(),
    /** Places and boards the query matches ("Go to"). */
    val places: List<SearchPlace> = emptyList(),
    val recent: List<String> = emptyList(),
    /** Every board, for the start page. */
    val boards: List<SearchPlace> = emptyList(),
) {
    val trimmed: String get() = query.trim()
    /** Fewer than two characters: the start page (recent searches and boards). */
    val showsStart: Boolean get() = trimmed.length < SearchModel.MIN_LENGTH
}

interface SearchActions {
    fun setQuery(query: String)
    fun retry()
    /** Keeps the query in Recent searches (Enter, or opening a result). */
    fun rememberQuery()
    fun forget(query: String)
    fun clearRecent()
    fun setDone(result: SearchResult, done: Boolean)
    /**
     * Enter: keeps the query and returns what to open: the first place or board it matches, else the
     * first task (searching at once if the debounce hasn't run yet). Null when nothing matched.
     */
    suspend fun submit(): SearchTarget?
}

private data class Found(val phase: SearchPhase = SearchPhase.Idle, val tasks: List<TaskSummary> = emptyList())

@HiltViewModel
class SearchViewModel @Inject constructor(
    private val source: SearchSource,
    private val messages: UserMessages,
    /** Keeps the search text when Android stops the app in the background. */
    private val saved: SavedStateHandle = SavedStateHandle(),
) : ViewModel(), SearchActions {
    internal var today: () -> String = { LocalDate.now(ZoneId.systemDefault()).toString() }

    private val query = MutableStateFlow(saved.get<String>(QUERY_KEY).orEmpty())
    private val found = MutableStateFlow(Found())
    private var job: Job? = null

    val state: StateFlow<SearchUiState> = combine(query, found, source.boards, source.recent) { q, f, boards, recent ->
        val words = SearchModel.words(q.trim())
        val day = today()
        SearchUiState(
            query = q,
            phase = f.phase,
            results = f.tasks.distinctBy { it.id }.map { SearchModel.result(it, words, day) },
            places = SearchModel.places(q, boards),
            recent = recent,
            boards = boards.map(SearchModel::board),
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), SearchUiState())

    init {
        viewModelScope.launch { runCatching { source.refreshBoards() } }
        // A search restored after the app was stopped runs again straight away.
        if (query.value.isNotBlank()) search(query.value.trim(), debounce = false)
    }

    override fun setQuery(query: String) {
        this.query.value = query
        saved[QUERY_KEY] = query
        search(query.trim(), debounce = true)
    }

    override fun retry() = search(query.value.trim(), debounce = false, force = true)

    /** Searches 250 ms after typing stops, from two characters; a newer query cancels an older one. */
    private fun search(q: String, debounce: Boolean, force: Boolean = false) {
        if (q.length < SearchModel.MIN_LENGTH) {
            job?.cancel()
            found.value = Found()
            return
        }
        val current = found.value.phase
        if (!force && (current == SearchPhase.Done(q) || current == SearchPhase.Searching(q))) return
        job?.cancel()
        job = viewModelScope.launch {
            if (debounce) delay(DEBOUNCE_MS)
            found.update { it.copy(phase = SearchPhase.Searching(q)) }
            found.value = try {
                Found(SearchPhase.Done(q), source.search(q))
            } catch (e: ApiException) {
                Found(SearchPhase.Failed(q, e.userText()))
            }
        }
    }

    override fun rememberQuery() {
        val q = query.value.trim()
        if (q.length < SearchModel.MIN_LENGTH) return
        viewModelScope.launch { source.saveRecent(SearchModel.remember(source.recent.first(), q)) }
    }

    override fun forget(query: String) {
        viewModelScope.launch { source.saveRecent(source.recent.first().filterNot { it == query }) }
    }

    override fun clearRecent() {
        viewModelScope.launch { source.saveRecent(emptyList()) }
    }

    /** Completes (or reopens) a found task: shown at once, saved, with Undo when completing. */
    override fun setDone(result: SearchResult, done: Boolean) {
        mark(result.id, done)
        viewModelScope.launch {
            try {
                source.setDone(result.id, done)
                if (done) messages.show("Completed ${result.key.ifEmpty { result.title }}", "Undo") {
                    mark(result.id, false)
                    try { source.setDone(result.id, false) } catch (e: ApiException) { mark(result.id, true); messages.error(e) }
                }
            } catch (e: ApiException) {
                mark(result.id, !done)
                messages.error(e)
            }
        }
    }

    private fun mark(id: String, done: Boolean) {
        found.update { f -> f.copy(tasks = f.tasks.map { if (it.id == id) it.copy(done = done) else it }) }
    }

    override suspend fun submit(): SearchTarget? {
        val q = query.value.trim()
        if (q.length < SearchModel.MIN_LENGTH) return null
        rememberQuery()
        SearchModel.places(q, source.boards.first()).firstOrNull()?.let { return SearchTarget.Place(it) }
        val phase = found.value.phase
        if (phase != SearchPhase.Done(q) && phase != SearchPhase.Searching(q)) search(q, debounce = false, force = true)
        val f = found.first { it.phase == SearchPhase.Done(q) || (it.phase as? SearchPhase.Failed)?.query == q || query.value.trim() != q }
        return if (f.phase == SearchPhase.Done(q)) f.tasks.firstOrNull()?.let { SearchTarget.Task(it.id) } else null
    }

    companion object {
        const val DEBOUNCE_MS = 250L
        private const val QUERY_KEY = "search.query"
    }
}
