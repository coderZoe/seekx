package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Reaction
import com.coderzoe.seekx.core.ReactionResult

/** 表态之前先做的：已经表过时提示，要扣鸡腿时先问，点赞直接做；message 是网页的原话 */
sealed interface ReactionStep {
    data class Already(val message: String) : ReactionStep

    data class Ask(val message: String) : ReactionStep

    data object Go : ReactionStep
}

/** 对楼层表态：点赞、投喂鸡腿、反对 */
class Reactions internal constructor(
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    private val wallet: Wallet,
    private val attendance: Attendance,
) {
    /** 表态，站点拒绝时抛出 SiteRefusal。站点给了表态后的鸡腿数时，钱包跟着更新 */
    suspend fun react(commentId: Long, reaction: Reaction): ReactionResult {
        val owner = sessionStore.identity
        val result = NodeSeek.parseReaction(site.post(NodeSeek.reactionRequest(commentId, reaction)))
        result.coin?.let { coin -> wallet.adjust(owner) { it.copy(coin = coin) } }
        return result
    }

    /** 对这层表这个态之前先做什么，照网页：投喂鸡腿前先查今天还有没有免费的，查不到时抛出，这次不表态 */
    suspend fun step(comment: Comment, reaction: Reaction): ReactionStep {
        NodeSeek.alreadyReacted(comment, reaction)?.let { return ReactionStep.Already(it) }
        return when (reaction) {
            Reaction.Upvote -> ReactionStep.Go
            Reaction.Like -> ReactionStep.Ask(NodeSeek.likeQuestion(attendance.freeLikes()))
            Reaction.Dislike -> ReactionStep.Ask(NodeSeek.dislikeQuestion())
        }
    }
}
