package com.coderzoe.seekx.core

import java.time.Instant

/** 私信的对方不超过几级时，网页提醒交易风险 */
private const val RISKY_LEVEL = 1

/** 站点给的未读数，message 包含私信和系统通知 */
data class UnreadCounts(val message: Int = 0, val atMe: Int = 0, val reply: Int = 0) {
    val all: Int get() = message + atMe + reply

    /** 去掉已经看过的 seen，每一项最少是 0 */
    fun without(seen: UnreadCounts) = UnreadCounts(
        (message - seen.message).coerceAtLeast(0),
        (atMe - seen.atMe).coerceAtLeast(0),
        (reply - seen.reply).coerceAtLeast(0),
    )
}


/** 一层楼的位置，页号由楼层算出 */
data class FloorRef(val postId: Long, val floor: Int)

/** 一条私信对话，preview 是最后一条消息的原文，unread 表示对方发来的消息还没看 */
data class Conversation(val peer: SiteUser, val lastId: Long, val preview: String, val time: Instant?, val unread: Boolean)

/** 通知列表里的一条：系统通知或者评论通知。key 在同一种通知里不重复 */
sealed interface Notice {
    val key: Long
    val viewed: Boolean
    val time: Instant?
}

/** 系统通知。类型由站点写入的固定文字决定，认不出的都是 [Other]，不会丢 */
sealed interface SystemNotice : Notice {
    val id: Long
    override val key: Long get() = id

    /** reaction 是 [Reaction.Upvote]（星辰点赞）或 [Reaction.Like]（投喂鸡腿） */
    data class CommentReacted(
        override val id: Long,
        override val viewed: Boolean,
        override val time: Instant?,
        val user: SiteUser,
        val reaction: Reaction,
        val floor: FloorRef,
    ) : SystemNotice

    data class PostReacted(
        override val id: Long,
        override val viewed: Boolean,
        override val time: Instant?,
        val user: SiteUser,
        val reaction: Reaction,
        val postId: Long,
        val title: String,
    ) : SystemNotice

    /** 关注的人发了新帖 */
    data class NewPost(
        override val id: Long,
        override val viewed: Boolean,
        override val time: Instant?,
        val user: SiteUser,
        val postId: Long,
    ) : SystemNotice {
        /** 通知里显示的是新帖主楼的标题 */
        val floor: FloorRef get() = FloorRef(postId, 0)
    }

    data class Other(
        override val id: Long,
        override val viewed: Boolean,
        override val time: Instant?,
        val blocks: List<Block>,
    ) : SystemNotice {
        val text: String get() = blocks.plainText()
    }
}

/** "回复主题"和"@我"里的一条评论。两个列表各有自己的通知 id，只在一个列表里时另一个为 null */
data class CommentNotice(
    val commentId: Long,
    val replyId: Long?,
    val mentionId: Long?,
    override val viewed: Boolean,
    val floor: FloorRef,
    val title: String,
    val user: SiteUser,
    override val time: Instant?,
) : Notice {
    override val key: Long get() = commentId
}

/** 一条评论和我的关系，由评论里站点写入的回复和引用标记决定 */
sealed interface CommentRelation {
    /** floor 是被回复的楼层，0 是我的帖子 */
    data class Reply(val floor: Int) : CommentRelation

    data class Quote(val floor: Int) : CommentRelation

    /** 在我的帖子下评论，没有标记我 */
    data object PostComment : CommentRelation

    /** 正文里提到了我，但不是回复或引用 */
    data object Mention : CommentRelation
}

/** 楼层回复或引用的目标，kind 是回复还是引用 */
data class SnippetTarget(val floor: Int, val name: String, val kind: ReplyKind)

/** 通知里显示的楼层内容：帖子标题、这层自己写的话（只有文字和表情）、回复或引用的目标 */
data class FloorSnippet(
    val title: String,
    val inlines: List<Inline>,
    val targets: List<SnippetTarget> = emptyList(),
)

/** 私信的对方，level 是等级 */
data class ChatPeer(val user: SiteUser, val level: Int) {
    /** 对方等级低时网页上的交易风险提醒，一行一句，第一句是标题：照站点通知页的脚本，对方不超过 1 级时提醒，不用提醒时为 null */
    val riskAlert: List<String>?
        get() = if (level > RISKY_LEVEL) null else listOf(
            "『温馨提醒』检测到对方用户等级只有Lv$level，账户风险较高",
            "与对方交易需要通过中介（详见交易版块置顶），禁止对方发起拼车",
            "切记不要通过虚拟币支付，不要通过telegram交易",
            "如果对方不愿意走中介，大概率是诈骗用户，及时发帖曝光并 @admin",
        )
}

/** text 是原文，blocks 是显示的内容 */
data class ChatMessage(
    val id: Long,
    val senderUid: Long,
    val viewed: Boolean,
    val time: Instant?,
    val text: String,
    val blocks: List<Block>,
)

/** 和某人的私信，站点没给全对方的信息时 peer 为 null */
data class Chat(val peer: ChatPeer?, val messages: List<ChatMessage>)
