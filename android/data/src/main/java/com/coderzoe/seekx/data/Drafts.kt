package com.coderzoe.seekx.data

import kotlinx.coroutines.CoroutineScope
import kotlinx.serialization.Serializable

private const val DRAFTS_FILE = "drafts.json"
private const val NEW_POST_FILE = "new-post-draft.json"
private const val NEW_POST_KEY = "new-post"

/** 草稿是写给哪儿的：发新帖只有一份；回复按帖子一份，回复的是谁写在草稿里的回复标记里；编辑按那一层（评论 id）一份 */
sealed interface DraftTarget {
    data object NewPost : DraftTarget

    data class Reply(val postId: Long) : DraftTarget

    data class Edit(val commentId: Long) : DraftTarget
}

/** 编辑框里的字：title 只有发帖和编辑主楼有 */
data class Draft(val title: String?, val content: String)

/** 存在本机的一份草稿，original 是编辑草稿开始写时那一层的原文 */
@Serializable
internal class SavedDraft(
    val key: String,
    val title: String? = null,
    val content: String,
    val originalTitle: String? = null,
    val originalContent: String? = null,
)

/** 没发出去的草稿：发帖一份，回复按帖子、编辑按那一层各一份，每个账号合计最多 [MAX_DRAFTS] 份，超了删最久没改过的；按账号存在本机，正文删空、编辑改回原文时删掉，编辑的那一层在别处改过时作废，清空缓存时一起删；设置里关掉时照样存，只是不拿出来 */
class Drafts internal constructor(storage: AccountStorage, sessionStore: SessionStore, private val settings: Settings, scope: CoroutineScope) {
    private val newPost = IdentityRecords(storage, sessionStore, scope, NEW_POST_FILE, SavedDraft.serializer(), 1, SavedDraft::key)
    private val others = IdentityRecords(storage, sessionStore, scope, DRAFTS_FILE, SavedDraft.serializer(), MAX_DRAFTS, SavedDraft::key)

    /** 打开编辑框时拿出来接着写的草稿，没有或设置里关掉了时为 null；original 是那一层现在的原文，和草稿开始写时的不一样时删掉这份草稿 */
    suspend fun offered(target: DraftTarget, original: Draft? = null): Draft? {
        if (!settings.offerDrafts.value) return null
        val saved = records(target).current().byKey[keyOf(target)] ?: return null
        if (original != null && (saved.originalTitle != original.title || saved.originalContent != original.content)) {
            remove(target)
            return null
        }
        return Draft(saved.title, saved.content)
    }

    /** 存下编辑框里现在的字，最近存的排最前面。正文是空的，或者编辑时和原文 original 一样，就删掉这份 */
    fun save(target: DraftTarget, draft: Draft, original: Draft? = null) {
        if (draft.content.isEmpty() || draft == original) return remove(target)
        val key = keyOf(target)
        records(target).put(key) { SavedDraft(key, draft.title, draft.content, original?.title, original?.content) }
    }

    fun remove(target: DraftTarget) = records(target).remove(setOf(keyOf(target)))

    /** 所有账号的草稿一共占多少字节 */
    internal suspend fun storedBytes(): Long = newPost.storedBytes() + others.storedBytes()

    /** 删掉所有账号的草稿 */
    internal suspend fun clearAll() {
        newPost.clearAll()
        others.clearAll()
    }

    private fun records(target: DraftTarget) = if (target == DraftTarget.NewPost) newPost else others

    private fun keyOf(target: DraftTarget): String = when (target) {
        DraftTarget.NewPost -> NEW_POST_KEY
        is DraftTarget.Reply -> "reply-${target.postId}"
        is DraftTarget.Edit -> "edit-${target.commentId}"
    }
}
