package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.PostSummary
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn

/** 帖子列表里哪些帖子显示：作者被屏蔽的、左滑屏蔽了的不显示，开着"隐藏高权限帖"时阅读等级比我高的不显示，开着"不显示置顶帖"时置顶帖不显示 */
class PostFilter internal constructor(
    private val blocks: BlockList,
    private val blockedPosts: Records<Long, BlockedPost>,
    private val myLevel: Int?,
    private val hidePinned: Boolean,
) {
    fun shows(post: PostSummary): Boolean = !hidden(post) && !(hidePinned && post.pinned) && !aboveMe(post)

    /** 轮播里的置顶帖：不显示置顶帖时一个都不显示，别的照屏蔽 */
    fun showsRotating(post: PostSummary): Boolean = !hidePinned && !hidden(post)

    private fun hidden(post: PostSummary) = blocks.hides(post.authorUid) || post.id in blockedPosts

    private fun aboveMe(post: PostSummary) = myLevel != null && NodeSeek.aboveLevel(post.readLimit, myLevel)
}

/** 跟着屏蔽名单、屏蔽的帖子、设置和登录状态变的列表过滤；隐藏高权限帖时没登录和登录已失效都算 0 级 */
internal fun postFilter(blocks: Blocks, blockedPosts: BlockedPosts, settings: Settings, session: StateFlow<SessionState>, scope: CoroutineScope): StateFlow<PostFilter> {
    fun filter(list: BlockList, posts: Records<Long, BlockedPost>, hideHigh: Boolean, hidePinned: Boolean, state: SessionState) =
        PostFilter(list, posts, if (hideHigh) state.level else null, hidePinned)
    val initial = filter(blocks.list.value, blockedPosts.posts.value, settings.hideHighLevelPosts.value, settings.hidePinnedPosts.value, session.value)
    return combine(blocks.list, blockedPosts.posts, settings.hideHighLevelPosts, settings.hidePinnedPosts, session, ::filter)
        .stateIn(scope, SharingStarted.WhileSubscribed(), initial)
}
