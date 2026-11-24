package app.taskeni.android.feature.inbox

import app.taskeni.android.data.DemoApi
import app.taskeni.android.model.FlagResult
import app.taskeni.android.model.InboxComment
import app.taskeni.android.model.InboxItem
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.InboxTask
import app.taskeni.android.model.Person
import app.taskeni.android.model.Reminder
import app.taskeni.android.network.ApiException
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * The Inbox over [DemoApi], with the cached page kept here and edited the way [InboxRepository]
 * does (optimistic, then sent). [failNext] makes the next call throw.
 */
class FakeInboxSource(private val demo: DemoApi = DemoApi(), private val pageSize: Int = 60) : InboxSource {
    override val page = MutableStateFlow<InboxPage?>(null)
    var failNext: ApiException? = null
    val calls = mutableListOf<String>()

    private fun check() { failNext?.let { failNext = null; throw it } }

    override suspend fun refresh() { calls += "refresh"; check(); page.value = demo.inbox(pageSize, null) }

    override suspend fun loadMore(): Boolean {
        calls += "loadMore"
        check()
        val current = page.value ?: return false
        val cursor = current.next ?: return false
        val next = demo.inbox(pageSize, cursor)
        page.value = current.copy(items = current.items + next.items, next = next.next, unread = next.unread)
        return next.next != null
    }

    private fun edit(ids: List<String>, f: (InboxItem) -> InboxItem) {
        val set = ids.toSet()
        page.value = page.value?.let { p -> p.copy(items = p.items.map { if (it.id in set) f(it) else it }) }
    }

    override suspend fun setRead(ids: List<String>, read: Boolean): FlagResult {
        calls += "setRead ${ids.sorted()} $read"; check()
        edit(ids) { it.copy(read = read) }
        return demo.setRead(ids, false, read)
    }

    override suspend fun markAllRead(): FlagResult {
        calls += "markAllRead"; check()
        page.value = page.value?.let { p -> p.copy(items = p.items.map { it.copy(read = true) }, unread = 0) }
        return demo.setRead(null, true, true)
    }

    override suspend fun setArchived(ids: List<String>, archived: Boolean): FlagResult {
        calls += "setArchived ${ids.sorted()} $archived"; check()
        edit(ids) { it.copy(archived = archived, read = if (archived) true else it.read) }
        return demo.setArchived(ids, false, archived)
    }

    override suspend fun setBookmarked(ids: List<String>, bookmarked: Boolean): FlagResult {
        calls += "setBookmarked ${ids.sorted()} $bookmarked"; check()
        edit(ids) { it.copy(bookmarked = bookmarked) }
        return demo.setBookmarked(ids, bookmarked)
    }

    override suspend fun remind(taskId: String, atMillis: Long): Reminder {
        calls += "remind $taskId"; check()
        val r = demo.addReminder(taskId, atMillis)
        val reminder = Reminder(r.id, taskId, r.at ?: atMillis.toDouble())
        page.value = page.value?.let { p -> p.copy(reminders = p.reminders.filter { it.taskId != taskId } + reminder) }
        return reminder
    }

    override suspend fun cancelReminder(id: String) {
        calls += "cancelReminder"; check()
        page.value = page.value?.let { p -> p.copy(reminders = p.reminders.filter { it.id != id }) }
        demo.deleteReminder(id)
    }

    override suspend fun likeComment(commentId: String, liked: Boolean) {
        calls += "like $commentId $liked"; check()
        page.value = page.value?.withComment(commentId) { it.liking(liked) }
    }

    override suspend fun setDone(taskId: String, done: Boolean) { calls += "done $taskId $done"; check() }
}

/** Fixed sample cards for Compose tests and screenshots (times relative to [now]). */
object InboxFixtures {
    val marco = Person("u_marco", "Marco Ruiz", "blue")
    val dana = Person("u_dana", "Dana Kim", "peach")
    val jun = Person("u_jun", "Jun Park", "green")
    val priya = Person("u_priya", "Priya Shah", "teal")

    fun task(id: String, key: String, title: String, board: String = "Marketing", boardId: String = "b_marketing", list: String = "Doing",
             due: String? = null, done: Boolean = false, mine: Boolean = true, icon: String = "megaphone", color: String = "#FFD6A5") =
        InboxTask(id, key, title, boardId, board, icon, null, color, list, done, due, null, listOf(priya, marco).take(if (mine) 2 else 1), mine)

    fun items(now: Double): List<InboxItem> {
        val brief = task("t3", "TSK-12", "Write the launch brief", due = "2026-11-23")
        val tour = task("t6", "TSK-20", "Record the product tour", due = "2026-11-24")
        val hero = task("t5", "TSK-17", "Approve homepage hero, round two", board = "Website", boardId = "b_website", list = "Review", icon = "globe", color = "#BDE0FE")
        val social = task("t13", "TSK-34", "Social posts for launch week", list = "Review", mine = false)
        val pricing = task("t14", "TSK-8", "Final pricing decision", list = "Done", done = true, mine = false)
        return listOf(
            InboxItem("n1", "mention", "mentioned you on", now - 9 * 60_000, actor = marco, task = brief, boardId = "b_marketing",
                comment = InboxComment("c31", "@Priya I added the pricing notes to the doc. Can you check the second message?", likes = 1)),
            InboxItem("n2", "assigned", "assigned you to", now - 52 * 60_000, actor = dana, task = tour, boardId = "b_marketing"),
            InboxItem("n3", "comment", "commented on", now - 3 * 3_600_000.0, actor = jun, task = hero, boardId = "b_website",
                comment = InboxComment("c51", "Second round is up. I went with the darker background.", likes = 2, liked = true)),
            InboxItem("n4", "deadline", "is due tomorrow", now - 26 * 3_600_000.0, read = true, task = tour, boardId = "b_marketing"),
            InboxItem("n5", "moved", "moved this to Review", now - 30 * 3_600_000.0, read = true, actor = jun, task = social, boardId = "b_marketing"),
            InboxItem("n6", "done", "completed this", now - 4 * 86_400_000.0, read = true, bookmarked = true, actor = marco, task = pricing, boardId = "b_marketing"),
            InboxItem("n7", "comment", "commented on", now - 12 * 86_400_000.0, read = true, actor = priya, task = social, boardId = "b_marketing",
                comment = InboxComment("c71", "Drafts are in the shared folder.")),
        )
    }
}
