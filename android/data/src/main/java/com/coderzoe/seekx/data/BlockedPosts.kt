package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.PostSummary
import java.time.Instant
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

private const val FILE_NAME = "blocked-posts.json"


/** 屏蔽的一个帖子，屏蔽时从列表的卡片记下：标题、分区、作者和卡片上的最后回复时间 */
@Serializable
class BlockedPost internal constructor(
    val postId: Long,
    val title: String,
    val category: String?,
    val authorUid: Long?,
    val authorName: String?,
    @SerialName("lastActive") private val lastActiveMillis: Long?,
) {
    val lastActive: Instant? get() = lastActiveMillis?.let(Instant::ofEpochMilli)
}

/** 屏蔽的帖子，由 app 自己做：在首页、推荐阅读的列表里左滑屏蔽，这两个列表里就不显示；按身份存在本机，最多 [MAX_BLOCKED_POSTS] 个 */
class BlockedPosts internal constructor(storage: AccountStorage, sessionStore: SessionStore, scope: CoroutineScope) {
    private val records = IdentityRecords(storage, sessionStore, scope, FILE_NAME, BlockedPost.serializer(), MAX_BLOCKED_POSTS, BlockedPost::postId)

    /** 当前身份屏蔽的帖子，最近屏蔽的在前 */
    val posts: StateFlow<Records<Long, BlockedPost>> = records.records

    fun block(post: PostSummary) = records.put(post.id) {
        BlockedPost(post.id, post.title, post.categoryName, post.authorUid, post.authorName, post.lastActive?.toEpochMilli())
    }

    fun unblock(postId: Long) = records.remove(setOf(postId))
}
