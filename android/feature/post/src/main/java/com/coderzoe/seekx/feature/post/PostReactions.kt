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

    /** 发出去、站点还没回话的表态：楼层编号和哪一种 */
    private var sending by mutableStateOf(emptySet<Pair<Long, Reaction>>())

    /** 收藏或取消收藏发出去了、站点还没回话 */
    var collecting by mutableStateOf(false)
        private set

    /** 表态：照数据层说的，已经表过时提示，要扣鸡腿时先问，点赞直接发 */
    fun react(comment: Comment, reaction: Reaction) {
        actions.launch {
            when (val step = reactions.step(comment, reaction)) {
                is ReactionStep.Already -> notify(Toast.hint(step.message))
                is ReactionStep.Ask -> pending = PendingReaction(comment, reaction, step.message)
                ReactionStep.Go -> send(comment, reaction)
            }
        }
    }

    fun reacting(comment: Comment, reaction: Reaction): Boolean = (comment.id to reaction) in sending

    fun cancel() {
        pending = null
    }

    fun confirm() {
        val confirmed = pending ?: return
        pending = null
        actions.launch { send(confirmed.comment, confirmed.reaction) }
    }

    /** 收藏或取消收藏：站点收下了才改按钮和收藏数，没收下时界面不变 */
    fun toggleCollected() {
        if (collecting) return
        val target = !feed.content.collected
        collecting = true
        actions.launch {
            try {
                val result = collections.set(postId, target)
                val now = feed.content
                val count = now.collectionCount + if (result.collected == now.collected) 0 else if (result.collected) 1 else -1
                feed.setCollected(result.collected, result.count ?: count)
            } finally {
                collecting = false
            }
        }
    }

    /** 发出表态，站点收下了才在楼层上标出来、更新数字，没收下时楼层不变 */
    private suspend fun send(comment: Comment, reaction: Reaction) {
        val key = comment.id to reaction
        if (key in sending) return
        sending = sending + key
        try {
            val result = reactions.react(comment.id, reaction)
            feed.updateComment(comment.id) {
                when (reaction) {
                    Reaction.Upvote -> it.copy(upvoted = true, upvoteCount = result.count ?: (it.upvoteCount + 1))
                    Reaction.Like -> it.copy(liked = true, likeCount = result.count ?: (it.likeCount + 1))
                    Reaction.Dislike -> it.copy(disliked = true, dislikeCount = result.count ?: (it.dislikeCount + 1))
                }
            }
        } finally {
            sending = sending - key
        }
    }
}
