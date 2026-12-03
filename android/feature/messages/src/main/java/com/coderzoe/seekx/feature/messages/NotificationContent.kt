package com.coderzoe.seekx.feature.messages

import com.coderzoe.seekx.core.CommentNotice
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SiteUser
import com.coderzoe.seekx.core.SystemNotice
import com.coderzoe.seekx.data.AlertItem
import com.coderzoe.seekx.data.FloorContents
import com.coderzoe.seekx.data.InboxAlert
import com.coderzoe.seekx.data.InboxKind
import com.coderzoe.seekx.ui.nameOrUid
import java.time.Instant

/** 一种消息在通知里的名字，和消息页一样，也是系统设置里通知类别的名字 */
internal val InboxKind.label: String
    get() = when (this) {
        InboxKind.Comments -> "评论和@"
        InboxKind.Chats -> "私信"
        InboxKind.Reactions -> "赞和鸡腿"
        InboxKind.Following -> "关注的人"
        InboxKind.System -> "系统通知"
    }

/** 一种消息有 count 条时通知的标题 */
private fun InboxKind.countTitle(count: Int): String = when (this) {
    InboxKind.Comments -> "$count 条新的评论和@"
    InboxKind.Chats -> "$count 条新私信"
    InboxKind.Reactions -> "$count 条新的赞和鸡腿"
    InboxKind.Following -> "关注的人发了 $count 篇新帖"
    InboxKind.System -> "$count 条新的系统通知"
}

/** 通知展开后的样子：几行（每条消息一行，最多 [NOTIFICATION_LINES] 行，more 是没列出来的条数），或者一整段字 */
internal sealed interface Expanded {
    class Lines(val title: String, val lines: List<String>, val more: Int) : Expanded

    class Text(val text: String) : Expanded
}

/** 一种消息的系统通知上写什么：标题、收起时的一行、展开后的样子、右边是谁的头像（没有时为 null）、几条、最新一条的时间，以及点开去哪 */
internal class NotificationContent(
    val title: String,
    val text: String,
    val expanded: Expanded?,
    val avatar: Long?,
    val count: Int,
    val time: Instant?,
    val target: NotificationTarget,
)

/** 不写内容时的样子：手机设了锁屏时藏起通知内容，锁屏上显示它 */
internal fun InboxAlert.hiddenContent(): NotificationContent =
    NotificationContent(kind.label, "${items.size} 条新消息", expanded = null, avatar = null, count = items.size, time = items.first().time, target = target())

/** 写出是谁、做了什么的样子；contents 是通知里的楼层内容，还没取到的楼层只写做了什么 */
internal fun InboxAlert.fullContent(contents: FloorContents): NotificationContent {
    val newest = items.first()
    val peers = items.mapNotNullTo(LinkedHashSet()) { (it as? AlertItem.OfMessage)?.peer?.uid }
    return when {
        kind == InboxKind.Chats && peers.size == 1 -> {
            val peer = (newest as AlertItem.OfMessage).peer
            val name = nameOrUid(peer.name, peer.uid)
            val texts = items.asReversed().map { it.describe(contents).text.orEmpty() }
            NotificationContent(
                title = name,
                text = texts.last(),
                expanded = if (items.size > 1) lines("$name（${items.size} 条）", texts) else Expanded.Text(texts.last()),
                avatar = peer.uid,
                count = items.size,
                time = newest.time,
                target = target(),
            )
        }
        items.size == 1 -> {
            val line = newest.describe(contents)
            val title = line.who?.let { nameOrUid(it.name, it.uid) } ?: kind.label
            val text = line.withoutName()
            NotificationContent(title, text, Expanded.Text(text), line.who?.uid, count = 1, newest.time, target())
        }
        else -> {
            val title = kind.countTitle(items.size)
            val texts = items.map { it.describe(contents).withName() }
            NotificationContent(title, texts.first(), lines(title, texts), newest.who?.uid, items.size, newest.time, target())
        }
    }
}

/** 点开去哪：私信只有一个人时进和他的对话，几个人时进消息页；别的进消息页里对应的通知列表 */
private fun InboxAlert.target(): NotificationTarget {
    val tab = kind.tab
    if (tab != null) return NotificationTarget.Notices(tab)
    val only = items.mapNotNullTo(LinkedHashSet()) { (it as? AlertItem.OfMessage)?.peer }.singleOrNull()
    val uid = only?.uid
    return if (uid != null) NotificationTarget.Chat(uid, only.name) else NotificationTarget.Messages
}

private fun lines(title: String, texts: List<String>) = Expanded.Lines(title, texts.take(NOTIFICATION_LINES), (texts.size - NOTIFICATION_LINES).coerceAtLeast(0))

/** 一条消息在通知里的一行：谁（系统通知没有人），做了什么（私信没有），内容（没有或还没取到时为 null） */
private class Line(val who: SiteUser?, val doing: String?, val text: String?) {
    /** 名字后面的部分 */
    fun withoutName(): String = listOfNotNull(doing, text).joinToString("：")

    /** 带上名字的一行 */
    fun withName(): String {
        val name = who?.let { nameOrUid(it.name, it.uid) } ?: return withoutName()
        return if (doing != null) "$name ${withoutName()}" else "$name：${text.orEmpty()}"
    }
}

private val AlertItem.who: SiteUser?
    get() = when (this) {
        is AlertItem.OfMessage -> peer
        is AlertItem.OfNotice -> when (val notice = notice) {
            is CommentNotice -> notice.user
            is SystemNotice.CommentReacted -> notice.user
            is SystemNotice.PostReacted -> notice.user
            is SystemNotice.NewPost -> notice.user
            is SystemNotice.Other -> null
        }
    }

private fun AlertItem.describe(contents: FloorContents): Line = when (this) {
    is AlertItem.OfMessage -> Line(peer, doing = null, oneLine(NodeSeek.plainText(message.blocks)))
    is AlertItem.OfNotice -> when (val notice = notice) {
        is CommentNotice -> Line(notice.user, contents.relation(notice).label(), contents[notice.floor].snippet?.let { oneLine(NodeSeek.plainText(it)) })
        is SystemNotice.CommentReacted -> Line(notice.user, notice.reaction.onComment(), contents[notice.floor].snippet?.let { oneLine(NodeSeek.plainText(it)) })
        is SystemNotice.PostReacted -> Line(notice.user, notice.reaction.onPost(), notice.title)
        is SystemNotice.NewPost -> Line(notice.user, NEW_POST_LABEL, contents[notice.floor].snippet?.title)
        is SystemNotice.Other -> Line(who = null, doing = null, oneLine(notice.text))
    }
}

/** 通知里一行放不下换行，换行换成空格；空的当作没有 */
private fun oneLine(text: String): String? = text.replace(Regex("\\s*\\n\\s*"), " ").trim().ifEmpty { null }
