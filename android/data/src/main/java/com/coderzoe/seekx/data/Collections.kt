package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.CollectResult
import com.coderzoe.seekx.core.MemberPost
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Page
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow

/** 我的收藏：收藏的帖子和收藏数，收藏和取消收藏。收藏数跟着站点页面和收藏操作更新，只放在内存里 */
class Collections internal constructor(private val site: SiteClient, private val sessionStore: SessionStore, scope: CoroutineScope) {
    private val state = AccountState<Int?>(sessionStore, scope) { null }

    /** 收藏了多少个帖子，没登录或还不知道时为 null */
    val count: StateFlow<Int?> = state.value

    /** 收藏的帖子的一页，page 是上一页给的 next，第一页不传 */
    suspend fun posts(page: Int? = null): Page<MemberPost, Int> {
        sessionStore.requireUser("登录后才能看收藏")
        val number = page ?: NodeSeek.FIRST_PAGE
        return site.read(NodeSeek.collectionsUrl(number)) { NodeSeek.parseCollections(it, number) }
    }

    /** 收藏或取消收藏帖子，站点拒绝时抛出 SiteRefusal。成功后收藏数跟着加一或减一，下一个站点页面会带来站点的准确数 */
    suspend fun set(postId: Long, collected: Boolean): CollectResult {
        val owner = sessionStore.identity
        val result = NodeSeek.parseCollect(site.post(NodeSeek.collectRequest(postId, collected)))
        state.update(owner) { count -> count?.let { (it + if (result.collected) 1 else -1).coerceAtLeast(0) } }
        return result
    }

    /** 站点页面带的 owner 这个身份的收藏数 */
    internal fun update(owner: Identity, count: Int) = state.update(owner) { count }
}
