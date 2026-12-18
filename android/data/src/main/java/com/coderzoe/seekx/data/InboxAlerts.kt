package com.coderzoe.seekx.data

import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.coderzoe.seekx.core.ChatMessage
import com.coderzoe.seekx.core.CommentNotice
import com.coderzoe.seekx.core.Notice
import com.coderzoe.seekx.core.SiteUser
import com.coderzoe.seekx.core.SystemNotice
import java.time.Instant
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** 每个账号记着的：在 app 里见过的、提醒过的消息 */
private const val SEEN_KEY = "alerts_seen"
private const val SENT_KEY = "alerts_sent"

/** 记着的消息的写法：评论 c 加评论编号，系统通知 s 加编号，私信 m 加对方 uid、点、消息编号 */
private const val COMMENT_MARK = "c"
private const val SYSTEM_MARK = "s"
private const val CHAT_MARK = "m"

/** 系统通知按这几种分开发，和消息页一样；tab 是消息页里对应的通知列表，私信没有 */
enum class InboxKind(val tab: NoticeTab?) {
    Comments(NoticeTab.Comments),
    Chats(null),
    Reactions(NoticeTab.Reactions),
    Following(NoticeTab.Following),
    System(NoticeTab.System),
}

/** 要提醒的一条：通知列表里的一条，或者对方发来的一条私信 */
sealed interface AlertItem {
    val time: Instant?

    class OfNotice internal constructor(val notice: Notice) : AlertItem {
        override val time: Instant? get() = notice.time
    }

    class OfMessage internal constructor(val peer: SiteUser, val message: ChatMessage) : AlertItem {
        override val time: Instant? get() = message.time
    }
}

/**
 * 一种消息要提醒的：items 是还没看、也没在 app 里见过的，从新到旧，空的时候这一种的通知该收掉；fresh 是其中还没提醒过的条数，为 0 时不用再响。
 * owner 是查的时候登录着的账号
 */
class InboxAlert internal constructor(val kind: InboxKind, val items: List<AlertItem>, val fresh: Int, internal val owner: Long)

/**
 * 系统通知要提醒什么，只管当前账号：app 不在前台时由后台定时调 [check]，向站点查一次未读数，等变了的列表重取完，挑出没看过的消息；
 * app 在前台时没看过的都记成见过（app 里有角标，不再提醒）。按账号记着见过的和提醒过的，只留现在还没看的
 */
class InboxAlerts internal constructor(
    private val unread: Unread,
    private val notices: Notices,
    private val chats: Chats,
    private val sessionStore: SessionStore,
    storage: AccountStorage,
    scope: CoroutineScope,
) {
    private val marks = AlertMarks(storage)
    private val process = ProcessLifecycleOwner.get().lifecycle

    /** 哪几种消息现在都看过了：列表取到了、里面没有没看的，这几种的通知可以收掉 */
    val allRead: Flow<Set<InboxKind>> = combine(notices.lists, chats.conversations) { lists, conversations ->
        InboxKind.entries.filterTo(HashSet()) { kind ->
            when (val tab = kind.tab) {
                null -> conversations?.none { it.unread != 0 } == true
                else -> lists.notices(tab)?.none { !it.viewed } == true
            }
        }
    }

    private val foreground: Boolean get() = process.currentState.isAtLeast(Lifecycle.State.STARTED)

    /** app 在前台期间，没看过的随时记成见过 */
    init {
        scope.launch {
            process.repeatOnLifecycle(Lifecycle.State.STARTED) {
                combine(notices.lists, chats.conversations) { _, _ -> }.collect { markSeen() }
            }
        }
    }

    /** 查一次新消息：app 在前台、没登录或者查不到时返回 null；查到时返回列表取到了的每种消息要提醒的，哪一种的通知发出去了再调 [markAlerted]。要在主线程调用 */
    suspend fun check(): List<InboxAlert>? {
        if (foreground) return null
        val uid = sessionStore.user?.uid ?: return null
        val owner = sessionStore.identity
        if (!withContext(SiteWork.poll("后台查看")) { unread.sync() }) return null
        if (foreground || sessionStore.identity != owner) return null
        val now = unseen()
        val seen = marks.seen(uid)
        val sent = marks.sent(uid)
        marks.save(uid, seen.filterTo(HashSet(), now::keeps), sent.filterTo(HashSet(), now::keeps))
        return now.items.map { (kind, items) ->
            val shown = items.filter { it.key !in seen }
            InboxAlert(kind, shown, shown.count { it.key !in sent }, uid)
        }
    }

    /** alert 这一种的通知发出去了：记下里面的消息提醒过了。要在主线程调用 */
    fun markAlerted(alert: InboxAlert) {
        marks.saveSent(alert.owner, marks.sent(alert.owner) + alert.items.map { it.key })
    }

    /** app 在前台：现在没看过的都记成见过 */
    private fun markSeen() {
        val uid = sessionStore.user?.uid ?: return
        val now = unseen()
        val seen = marks.seen(uid).filterTo(HashSet(), now::keeps) + now.items.values.flatten().map { it.key }
        marks.save(uid, seen, marks.sent(uid).filterTo(HashSet(), now::keeps))
    }

    /** 现在没看过的消息：只有列表取到了的那几种；不知道的部分是列表没取到、未读数又不是 0 的，或者私信里内容没取到的对话 */
    private fun unseen(): Unseen {
        val counts = unread.counts.value
        val lists = notices.lists.value
        val unreadChats = chats.unreadChats()
        val items = LinkedHashMap<InboxKind, List<AlertItem>>()
        val unknown = mutableListOf<String>()
        InboxKind.entries.forEach { kind ->
            val list = kind.tab?.let(lists::notices) ?: return@forEach
            items[kind] = list.filterNot { it.viewed }.map(AlertItem::OfNotice)
        }
        if (lists.comments == null && counts.reply + counts.atMe > 0) unknown += COMMENT_MARK
        if (lists.system == null && counts.message > 0) unknown += SYSTEM_MARK
        if (unreadChats != null) {
            items[InboxKind.Chats] = unreadChats.flatMap { chat -> chat.messages.orEmpty().map { AlertItem.OfMessage(chat.peer, it) } }.sortedByDescending { it.time }
            unreadChats.filter { it.messages == null }.forEach { unknown += chatMark(it.peer.uid) }
        } else if (counts.message > 0) {
            unknown += CHAT_MARK
        }
        return Unseen(items, unknown)
    }

}

/** 现在没看过的消息，按种类；unknown 是不知道有哪些没看的那几部分的写法开头 */
private class Unseen(val items: Map<InboxKind, List<AlertItem>>, private val unknown: List<String>) {
    private val current = items.values.flatten().mapTo(HashSet()) { it.key }

    /** 记着的这一条还要留着：它还没看，或者它所在的那部分现在不知道 */
    fun keeps(key: String): Boolean = key in current || unknown.any(key::startsWith)
}

/** 每个账号记着的：在 app 里见过的、提醒过的消息，每条记成 [AlertItem.key] */
internal class AlertMarks(private val storage: AccountStorage) {
    /** uid 这个账号在 app 里见过的 */
    fun seen(uid: Long): Set<String> = read(uid, SEEN_KEY)

    /** uid 这个账号提醒过的 */
    fun sent(uid: Long): Set<String> = read(uid, SENT_KEY)

    fun save(uid: Long, seen: Set<String>, sent: Set<String>) {
        storage.preferencesOf(uid).edit().putStringSet(SEEN_KEY, seen).putStringSet(SENT_KEY, sent).apply()
    }

    fun saveSent(uid: Long, sent: Set<String>) {
        storage.preferencesOf(uid).edit().putStringSet(SENT_KEY, sent).apply()
    }

    private fun read(uid: Long, name: String): Set<String> = storage.preferencesOf(uid).getStringSet(name, null).orEmpty().toSet()
}

private fun chatMark(uid: Long?) = "$CHAT_MARK$uid."

/** 这条消息在本机记着时的写法 */
internal val AlertItem.key: String
    get() = when (this) {
        is AlertItem.OfNotice -> when (val notice = notice) {
            is CommentNotice -> "$COMMENT_MARK${notice.commentId}"
            is SystemNotice -> "$SYSTEM_MARK${notice.id}"
        }
        is AlertItem.OfMessage -> "${chatMark(peer.uid)}${message.id}"
    }
