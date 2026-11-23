package app.taskeni.android.feature.inbox

import app.taskeni.android.data.ApiProvider
import app.taskeni.android.data.CacheKeys
import app.taskeni.android.data.InboxRepository
import app.taskeni.android.data.SnapshotCache
import app.taskeni.android.data.TaskRepository
import app.taskeni.android.model.FlagResult
import app.taskeni.android.model.InboxComment
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.Reminder
import app.taskeni.android.network.ApiException
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.android.components.ViewModelComponent
import kotlinx.coroutines.flow.Flow
import javax.inject.Inject

/**
 * What the Inbox reads and writes. The app's implementation is [RepositoryInboxSource] (the cached
 * Inbox in [InboxRepository]); tests give the view model a small fake.
 */
interface InboxSource {
    val page: Flow<InboxPage?>
    suspend fun refresh()
    /** Appends the next page; false at the end. */
    suspend fun loadMore(): Boolean
    suspend fun setRead(ids: List<String>, read: Boolean): FlagResult
    suspend fun markAllRead(): FlagResult
    suspend fun setArchived(ids: List<String>, archived: Boolean): FlagResult
    suspend fun setBookmarked(ids: List<String>, bookmarked: Boolean): FlagResult
    suspend fun remind(taskId: String, atMillis: Long): Reminder
    suspend fun cancelReminder(id: String)
    suspend fun likeComment(commentId: String, liked: Boolean)
    suspend fun setDone(taskId: String, done: Boolean)
}

class RepositoryInboxSource @Inject constructor(
    private val inbox: InboxRepository,
    private val tasks: TaskRepository,
    private val apis: ApiProvider,
    private val cache: SnapshotCache,
) : InboxSource {
    override val page: Flow<InboxPage?> = inbox.page
    override suspend fun refresh() = inbox.refresh()
    override suspend fun loadMore() = inbox.loadMore()
    override suspend fun setRead(ids: List<String>, read: Boolean) = inbox.setRead(ids, read)
    override suspend fun markAllRead() = inbox.markAllRead()
    override suspend fun setArchived(ids: List<String>, archived: Boolean) = inbox.setArchived(ids, archived)
    override suspend fun setBookmarked(ids: List<String>, bookmarked: Boolean) = inbox.setBookmarked(ids, bookmarked)
    override suspend fun remind(taskId: String, atMillis: Long) = inbox.remind(taskId, atMillis)
    override suspend fun cancelReminder(id: String) = inbox.cancelReminder(id)
    override suspend fun setDone(taskId: String, done: Boolean) = tasks.setDone(taskId, done)

    /**
     * Likes a comment from the Inbox: shown at once in the cached Inbox, then the server's count is
     * written back. On failure the like goes back and the error is thrown.
     */
    override suspend fun likeComment(commentId: String, liked: Boolean) {
        cache.update(CacheKeys.INBOX, InboxPage.serializer()) { it.withComment(commentId) { c -> c.liking(liked) } }
        try {
            val (isLiked, likes) = apis.api.likeComment(commentId, liked)
            cache.update(CacheKeys.INBOX, InboxPage.serializer()) { it.withComment(commentId) { c -> c.copy(liked = isLiked, likes = likes) } }
        } catch (e: ApiException) {
            cache.update(CacheKeys.INBOX, InboxPage.serializer()) { it.withComment(commentId) { c -> c.liking(!liked) } }
            throw e
        }
    }
}

/** The same comment liked (or not) in every update that quotes it. */
internal fun InboxPage.withComment(commentId: String, edit: (InboxComment) -> InboxComment): InboxPage =
    copy(items = items.map { n -> if (n.comment?.id == commentId) n.copy(comment = edit(n.comment)) else n })

internal fun InboxComment.liking(liked: Boolean): InboxComment =
    if (this.liked == liked) this else copy(liked = liked, likes = (likes + if (liked) 1 else -1).coerceAtLeast(0))

@Module
@InstallIn(ViewModelComponent::class)
abstract class InboxModule {
    @Binds abstract fun inboxSource(impl: RepositoryInboxSource): InboxSource
}
