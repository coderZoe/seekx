package com.coderzoe.seekx.feature.messages

import com.coderzoe.seekx.core.CommentRelation
import com.coderzoe.seekx.core.Reaction

/* 通知里写在名字后面的"做了什么"，消息页的通知列表和手机的系统通知都用 */

internal const val NEW_POST_LABEL = "发布了新帖子"

internal fun Reaction.onComment() = if (this == Reaction.Upvote) "星辰点赞了你的评论" else "给你的评论投喂了鸡腿"

internal fun Reaction.onPost() = if (this == Reaction.Upvote) "星辰点赞了你的帖子" else "给你的帖子投喂了鸡腿"

internal fun CommentRelation.label() = when (this) {
    is CommentRelation.Reply -> if (floor == 0) "回复了你的帖子" else "回复了你的评论"
    is CommentRelation.Quote -> if (floor == 0) "引用了你的帖子" else "引用了你的评论"
    CommentRelation.PostComment -> "评论了你的帖子"
    CommentRelation.Mention -> "提到了你"
}
