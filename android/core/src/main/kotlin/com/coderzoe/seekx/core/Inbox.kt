package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.add
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

private const val CONVERSATIONS = "msgArray"
private const val NOTICES = "data"
private const val CREATED_AT = "created_at"

/** 消息：未读数、评论和 @ 的通知、私信（系统通知也是私信）的地址、请求和解析。站点拒绝时抛出 [SiteRefusal] */
internal object Inbox {
    /** 系统通知是这个账号发来的私信 */
    const val SYSTEM_UID = 5230L

    val UNREAD_URL = siteApi("/api/notification/unread-count")

    /** 别人在我的帖子下的评论，网页叫"回复主题" */
    val REPLY_LIST_URL = siteApi("/api/notification/reply-to-me/list")

    /** 正文标记了我的评论，"回复"和"引用"按钮都算 */
    val MENTION_LIST_URL = siteApi("/api/notification/at-me/list")

    val CONVERSATION_LIST_URL = siteApi("/api/notification/message/list")

    /** 和某人的私信内容，uid 为 [SYSTEM_UID] 时是系统通知 */
    fun chatUrl(uid: Long) = siteApi("/api/notification/message/with/$uid")

    /** 网页上和某人私信的页面 /notification#/message?mode=talk&to=uid，参数的先后不定 */
    private val CHAT_PATH = Regex("^/notification/?#/message\\?([^#]*)$")

    /** 网页上和 uid 私信的页面地址 */
    fun chatPage(uid: Long) = "${NodeSeek.BASE_URL}/notification#/message?mode=talk&to=$uid"

    /** 私信页面地址里对方的 uid，别的地址返回 null */
    fun chatLink(url: String): Long? {
        val query = SiteLinks.path(url)?.let(CHAT_PATH::matchEntire)?.groupValues?.get(1) ?: return null
        val params = query.split('&').associate { it.substringBefore('=') to it.substringAfter('=', "") }
        return if (params["mode"] == "talk") params["to"]?.toLongOrNull() else null
    }

    fun markRepliesViewed(ids: List<Long>) = markViewed("reply-to-me", "replys", ids)

    fun markMentionsViewed(ids: List<Long>) = markViewed("at-me", "atMe", ids)

    fun markMessagesViewed(ids: List<Long>) = markViewed("message", "messages", ids)

    /** 楼主打开自己帖子的一页时网页发的：这些楼层（评论编号）里回复我的通知看过了 */
    fun markFloorRepliesViewed(commentIds: List<Long>) = SiteRequest(
        path = "/api/notification/reply-to-me/markViewedComments",
        body = Requests.json { putJsonArray("comments") { commentIds.forEach { add(it) } } },
    )

    fun sendRequest(receiverUid: Long, content: String, markdown: Boolean) = SiteRequest(
        path = "/api/notification/message/send",
        body = Requests.json {
            put("receiverUid", receiverUid)
            put("content", content)
            put("markdown", markdown)
        },
    )

    /** 评论和我的关系：评论内容里回复或引用了我的哪一层；还没取到评论内容时只能从所在列表判断 */
    fun relation(notice: CommentNotice, snippet: FloorSnippet?, myName: String?): CommentRelation {
        val target = targetOf(snippet, myName)
        return when {
            target?.kind == ReplyKind.Quote -> CommentRelation.Quote(target.floor)
            target != null -> CommentRelation.Reply(target.floor)
            notice.mentionId != null -> CommentRelation.Mention
            else -> CommentRelation.PostComment
        }
    }

    /** 评论回复或引用了我的那一层，通知里要显示我在那一层的原话；指向主楼时只显示帖子标题，为 null */
    fun originalFloor(snippet: FloorSnippet?, myName: String?): Int? = targetOf(snippet, myName)?.floor?.takeIf { it > 0 }

    /** 评论内容里第一个回复或引用我的 */
    private fun targetOf(snippet: FloorSnippet?, myName: String?) = myName?.let { me -> snippet?.targets?.firstOrNull { it.name == me } }

    fun unread(text: String): UnreadCounts = unreadCounts(Responses.accepted(text)["unreadCount"] as? JsonObject)

    /** 未读数接口和页面里的 unViewedCount 一样分成这几项，另有一项 all 是它们的和 */
    fun unreadCounts(counts: JsonObject?) = UnreadCounts(counts?.int("message") ?: 0, counts?.int("atMe") ?: 0, counts?.int("reply") ?: 0)

    /** 和网页一样按对方去重，自己发出的最后一条算已读 */
    fun conversations(text: String, myUid: Long): List<Conversation> =
        Responses.accepted(text).items(CONVERSATIONS).mapNotNull { conversation(it, myUid) }
            .distinctBy { it.peer.uid }
            .sortedByDescending { it.time }

    fun commentNotices(replies: String, mentions: String): List<CommentNotice> {
        val fromReplies = Responses.accepted(replies).items(NOTICES).mapNotNull { commentNotice(it, mention = false) }
        val fromMentions = Responses.accepted(mentions).items(NOTICES).mapNotNull { commentNotice(it, mention = true) }
        return (fromReplies + fromMentions)
            .groupBy { it.commentId }
            .values
            .map { same -> same.reduce(::combine) }
            .sortedByDescending { it.time }
    }

    fun chat(text: String): Chat {
        val json = Responses.accepted(text)
        return Chat(
            peer = (json["talkTo"] as? JsonObject)?.let(::chatPeer),
            messages = json.items(CONVERSATIONS).mapNotNull(::chatMessage).distinctBy { it.id },
        )
    }

    fun blocks(text: String, markdown: Boolean): List<Block> = if (markdown) Markdown.blocks(text) else Markdown.plainBlocks(text)

    /** 按发送时间从旧到新的原始消息，系统通知也是这个结构 */
    fun messages(text: String): List<JsonObject> = Responses.accepted(text).items(CONVERSATIONS)

    /** 标记通知已读，list 是接口路径里的列表名，field 是内容里的字段名 */
    private fun markViewed(list: String, field: String, ids: List<Long>) = SiteRequest(
        path = "/api/notification/$list/markViewed",
        body = Requests.json { putJsonArray(field) { ids.forEach { add(it) } } },
    )

    private fun conversation(json: JsonObject, myUid: Long): Conversation? {
        val sender = json.long("sender_id") ?: return null
        val receiver = json.long("receiver_id") ?: return null
        val sentByMe = sender == myUid
        return Conversation(
            peer = SiteUser(
                uid = if (sentByMe) receiver else sender,
                name = json.str(if (sentByMe) "receiver_name" else "sender_name"),
            ),
            lastId = json.long("max_id") ?: return null,
            preview = json.str("content").orEmpty(),
            time = json.time(CREATED_AT),
            unread = !sentByMe && !json.flag("viewed"),
        )
    }

    private fun commentNotice(json: JsonObject, mention: Boolean): CommentNotice? {
        val id = json.long("id") ?: return null
        return CommentNotice(
            commentId = json.long("comment_id") ?: return null,
            replyId = id.takeUnless { mention },
            mentionId = id.takeIf { mention },
            viewed = json.flag("viewed"),
            floor = FloorRef(json.long("post_id") ?: return null, json.int("floor_id") ?: return null),
            title = json.str("title").orEmpty(),
            user = SiteUser(json.long("commenter_id"), json.str("commenter_name")),
            time = json.time(CREATED_AT),
        )
    }

    /** 两个列表各记各的已读状态，有一边没看就算没看 */
    private fun combine(first: CommentNotice, second: CommentNotice) = first.copy(
        replyId = first.replyId ?: second.replyId,
        mentionId = first.mentionId ?: second.mentionId,
        viewed = first.viewed && second.viewed,
    )

    private fun chatPeer(json: JsonObject): ChatPeer? =
        ChatPeer(SiteUser(json.long("member_id") ?: return null, json.str("member_name")), json.int("rank") ?: return null)

    private fun chatMessage(json: JsonObject): ChatMessage? {
        val text = json.str("content").orEmpty()
        return ChatMessage(
            id = json.long("id") ?: return null,
            senderUid = json.long("sender_id") ?: return null,
            viewed = json.flag("viewed"),
            time = json.time(CREATED_AT),
            text = text,
            blocks = blocks(text, json.flag("is_markdown")),
        )
    }
}
