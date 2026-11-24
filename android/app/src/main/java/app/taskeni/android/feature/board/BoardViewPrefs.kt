package app.taskeni.android.feature.board

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.first
import javax.inject.Inject
import javax.inject.Singleton

private val Context.boardViews: DataStore<Preferences> by preferencesDataStore(name = "board_views")

/** The last view used on each board (iOS `boardView.<id>`). Open so tests can keep it in memory. */
@Singleton
open class BoardViewPrefs @Inject constructor(@ApplicationContext private val context: Context) {
    open suspend fun get(boardId: String): BoardView? =
        runCatching { BoardView.of(context.boardViews.data.first()[key(boardId)]) }.getOrNull()

    open suspend fun set(boardId: String, view: BoardView) {
        runCatching { context.boardViews.edit { it[key(boardId)] = view.wire } }
    }

    private fun key(boardId: String) = stringPreferencesKey("boardView.$boardId")
}
