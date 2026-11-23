package app.taskeni.android.feature.search

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import app.taskeni.android.data.BoardsRepository
import app.taskeni.android.data.SearchRepository
import app.taskeni.android.data.TaskRepository
import app.taskeni.android.model.BoardsEntry
import app.taskeni.android.model.TaskSummary
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.android.components.ViewModelComponent
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import javax.inject.Inject
import javax.inject.Singleton

/** What Search reads and writes. The app's implementation is [RepositorySearchSource]; tests use a fake. */
interface SearchSource {
    suspend fun search(query: String): List<TaskSummary>
    val boards: Flow<List<BoardsEntry>>
    suspend fun refreshBoards()
    val recent: Flow<List<String>>
    suspend fun saveRecent(list: List<String>)
    suspend fun setDone(taskId: String, done: Boolean)
}

class RepositorySearchSource @Inject constructor(
    private val search: SearchRepository,
    private val boardsRepo: BoardsRepository,
    private val tasks: TaskRepository,
    private val recents: RecentSearchStore,
) : SearchSource {
    override suspend fun search(query: String) = search.search(query)
    override val boards: Flow<List<BoardsEntry>> = boardsRepo.boards.map { it?.boards.orEmpty() }
    override suspend fun refreshBoards() = boardsRepo.refresh()
    override val recent: Flow<List<String>> = recents.items
    override suspend fun saveRecent(list: List<String>) = recents.save(list)
    override suspend fun setDone(taskId: String, done: Boolean) = tasks.setDone(taskId, done)
}

private val Context.searchPrefs: DataStore<Preferences> by preferencesDataStore(name = "search")

/** Recent searches, kept on the device (newest first, eight at most), like iOS `recentSearches`. */
@Singleton
class RecentSearchStore @Inject constructor(@ApplicationContext private val context: Context) {
    private val key = stringPreferencesKey("recentSearches")

    val items: Flow<List<String>> = context.searchPrefs.data.map { p ->
        p[key].orEmpty().split('\n').filter { it.isNotBlank() }
    }

    suspend fun save(list: List<String>) {
        context.searchPrefs.edit { it[key] = list.joinToString("\n") }
    }
}

@Module
@InstallIn(ViewModelComponent::class)
abstract class SearchModule {
    @Binds abstract fun searchSource(impl: RepositorySearchSource): SearchSource
}
