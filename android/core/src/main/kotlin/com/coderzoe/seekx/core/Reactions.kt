package com.coderzoe.seekx.core

import kotlinx.serialization.json.put

/** 楼层的三种表态：点赞免费，鸡腿和反对消耗鸡腿，都只能做一次 */
enum class Reaction(internal val api: String) {
    Upvote("upvote"),
    Like("like"),
    Dislike("dislike"),
}

/** count 是操作后的数量，coin 是操作后自己的鸡腿数 */
data class ReactionResult(val count: Int?, val coin: Int?)

/** 对楼层表态，提示和确认的话和网页一样 */
internal object Reactions {
    private const val DISLIKE_QUESTION = "是否反对该回答，这将消耗你两个鸡腿"
    private const val FREE_LIKE_QUESTION = "是否投喂鸡腿，本次投喂免费"
    private const val LIKE_QUESTION = "是否投喂鸡腿，这将消耗你一个鸡腿"

    /** 已经对这层表过这个态时网页提示的话，没表过时为 null */
    fun already(comment: Comment, reaction: Reaction): String? = when (reaction) {
        Reaction.Upvote -> "已经点过赞了".takeIf { comment.upvoted }
        Reaction.Like -> "已经进行过加鸡腿操作".takeIf { comment.liked }
        Reaction.Dislike -> "已经进行过反对操作".takeIf { comment.disliked }
    }

    /** 投喂鸡腿前问的话，看今天还有没有免费的 */
    fun likeQuestion(freeLikes: FreeLikes): String = if (freeLikes.left) FREE_LIKE_QUESTION else LIKE_QUESTION

    /** 反对前问的话 */
    fun dislikeQuestion(): String = DISLIKE_QUESTION

    fun request(commentId: Long, reaction: Reaction) = SiteRequest(
        path = "/api/statistics/${reaction.api}",
        body = Requests.json {
            put("commentId", commentId)
            put("action", Requests.ADD)
        },
    )

    fun result(text: String): ReactionResult {
        val json = Responses.accepted(text)
        return ReactionResult(json.int("current"), json.int("coin"))
    }
}
