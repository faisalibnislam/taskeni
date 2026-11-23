package app.taskeni.android.feature.board

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.navigation3.runtime.NavKey
import app.taskeni.android.data.DemoApi
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardsData
import app.taskeni.android.model.HomeData
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.shell.Navigator
import app.taskeni.android.shell.Tab
import kotlinx.coroutines.runBlocking
import java.time.LocalDate
import java.time.YearMonth
import java.util.Locale

/** Sample boards from the demo world on a fixed day, for Compose tests and screenshots. */
object BoardFixtures {
    const val TODAY = "2026-11-23"

    private val demo by lazy { DemoApi().apply { reset(LocalDate.parse(TODAY)) } }

    fun detail(id: String = "b_marketing"): BoardDetail = runBlocking { demo.board(id) }
    fun home(): HomeData = runBlocking { demo.home() }
    fun boards(): BoardsData = runBlocking { demo.boards() }

    fun state(view: BoardView, id: String = "b_marketing", folded: Set<String> = setOf(ListSection.DONE_SECTION), selected: String = TODAY): BoardUiState {
        val d = detail(id)
        val built = BoardBuilder.build(d, TODAY)
        return BoardUiState(
            boardId = d.id, name = d.name, icon = d.icon, colorHex = d.colorHex, private = d.private, description = d.description,
            starred = id == "b_marketing", view = view, viewResolved = true, loaded = true, today = TODAY, built = built,
            calendar = BoardBuilder.calendar(YearMonth.of(2026, 11), selected, TODAY, built.byDay, built.undated, Locale.US),
            folded = folded,
        )
    }
}

/** Records what screens ask the navigator for. */
class RecordingNavigator : Navigator {
    val pushed = mutableListOf<NavKey>()
    var quickAdds = 0
    override val currentTab: Tab = Tab.Boards
    override fun select(tab: Tab) = Unit
    override fun push(key: NavKey) { pushed += key }
    override fun back() = Unit
    override fun quickAdd(boardId: String?, listId: String?, text: String?) { quickAdds++ }
    override fun openPath(path: String) = Unit
}

@Composable
fun TestHost(appearance: Appearance = Appearance.Light, navigator: Navigator = RecordingNavigator(), content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalNavigator provides navigator) {
        TaskeniTheme(appearance) { content() }
    }
}

/** Board actions that remember what was asked. */
class RecordingBoardActions : BoardActions {
    val calls = mutableListOf<String>()
    override fun openTask(id: String) { calls += "open:$id" }
    override fun refresh() { calls += "refresh" }
    override fun toggleStar() { calls += "star" }
    override fun selectView(view: BoardView) { calls += "view:${view.wire}" }
    override fun move(taskId: String, listId: String, index: Int?) { calls += "move:$taskId:$listId:$index" }
    override fun setDone(taskId: String, done: Boolean) { calls += "done:$taskId:$done" }
    override fun addCard(listId: String, title: String, due: String?) { calls += "add:$listId:$title:$due" }
    override fun toggleFold(section: String) { calls += "fold:$section" }
    override fun shiftMonth(by: Int) { calls += "month:$by" }
    override fun selectDay(iso: String) { calls += "day:$iso" }
    override fun newTask() { calls += "new" }
}
