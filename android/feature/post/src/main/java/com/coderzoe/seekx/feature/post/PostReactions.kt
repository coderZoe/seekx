package com.coderzoe.seekx.feature.post

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.Reaction
import com.coderzoe.seekx.data.Collections
import com.coderzoe.seekx.data.ReactionStep
import com.coderzoe.seekx.data.Reactions
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.Work

/** 等待确认的鸡腿或反对 */
internal data class PendingReaction(val comment: Comment, val reaction: Reaction, val message: String)

/** 楼层的表态和帖子的收藏 */
internal class PostReactions(
    private val reactions: Reactions,
    private val collections: Collections,
    private val postId: Long,
    private val feed: PostFeed,
    private val actions: Work,
    private val notify: (Toast) -> Unit,
) {
    var pending by mutableStateOf<PendingReaction?>(null)
        private set

    /** 表态：照数据层说的，已经表过时提示，要扣鸡腿时先问，点赞直接做 */
    fun react(comment: Comment, reaction: Reaction) {
        actions.launch {
            when (val step = reactions.step(comment, reaction)) {
                is ReactionStep.Already -> notify(Toast.hint(step.message))
                is ReactionStep.Ask -> pending = PendingReaction(comment, reaction, step.message)
                ReactionStep.Go -> upvote(comment)
            }
        }
    }

    /** 点赞：先更新界面，失败时恢复 */
    private suspend fun upvote(comment: Comment) {
        feed.updateComment(comment.id) { it.copy(upvoted = true, upvoteCount = it.upvoteCount + 1) }
        try {
            val result = reactions.react(comment.id, Reaction.Upvote)
            feed.updateComment(comment.id) { it.copy(upvoteCount = result.count ?: it.upvoteCount) }
        } catch (e: Exception) {
            feed.updateComment(comment.id) { it.copy(upvoted = false, upvoteCount = it.upvoteCount - 1) }
            throw e
        }
    }

    fun cancel() {
        pending = null
    }

    fun confirm() {
        val confirmed = pending ?: return
        pending = null
        actions.launch {
            val result = reactions.react(confirmed.comment.id, confirmed.reaction)
            feed.updateComment(confirmed.comment.id) {
                when (confirmed.reaction) {
                    Reaction.Like -> it.copy(liked = true, likeCount = result.count ?: it.likeCount)
                    Reaction.Dislike -> it.copy(disliked = true, dislikeCount = result.count ?: it.dislikeCount)
                    Reaction.Upvote -> it
                }
            }
        }
    }

    /** 收藏或取消收藏：先更新界面，失败时恢复 */
    fun toggleCollected() {
        val before = feed.content
        val target = !before.collected
        feed.setCollected(target, before.collectionCount + if (target) 1 else -1)
        actions.launch {
            try {
                val result = collections.set(postId, target)
                feed.setCollected(result.collected, result.count ?: feed.content.collectionCount)
            } catch (e: Exception) {
                feed.setCollected(before.collected, before.collectionCount)
                throw e
            }
        }
    }
}
