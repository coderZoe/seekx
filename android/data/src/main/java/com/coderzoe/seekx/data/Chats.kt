package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.Chat
import com.coderzoe.seekx.core.ChatMessage
import com.coderzoe.seekx.core.Conversation
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.SiteUser
import com.coderzoe.seekx.core.UnreadCounts
import java.time.Instant
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** 私信列表里的一个对话。unread 是对方发来、还没看的条数：都看过时为 0，有没看的但对话内容没取到、数不出来时为 null */
class ChatSummary internal constructor(val conversation: Conversation, val unread: Int?) {
    internal fun read() = ChatSummary(conversation.copy(unread = false), 0)
}

/** 一个对话里对方发来、还没看的私信，从旧到新；对话内容没取到、数不出来时 messages 为 null */
internal class UnreadChat(val peer: SiteUser, val messages: List<ChatMessage>?)

/** 我发出去、还没在取回的对话里出现的一条私信；key 在这次运行中不重复 */
class OutgoingMessage internal constructor(val key: Long, val message: ChatMessage, internal val markdown: Boolean, val state: OutgoingState) {
    internal fun with(state: OutgoingState) = OutgoingMessage(key, message, markdown, state)
}

/** 发出去的私信现在怎样 */
sealed interface OutgoingState {
    /** 正在发 */
    data object Sending : OutgoingState

    /** 站点收下了，还没重取到有它的对话；order 是收下的先后 */
    class Sent internal constructor(internal val order: Long) : OutgoingState

    /** 没发出去，reason 是给用户看的原因 */
    class Failed internal constructor(val reason: String) : OutgoingState
}

/** 私信：对话列表、和某人的私信、已读、发私信；未读数里私信那一项变了时重取对话列表，有没看过的消息的对话跟着一起取好，数完再一起更新 */
class Chats internal constructor(
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    private val unread: Unread,
    private val scope: CoroutineScope,
) {
    private val state = AccountState<List<ChatSummary>?>(sessionStore, scope) { null }
    private val system = AccountState<Conversation?>(sessionStore, scope) { null }

    /** 对方 uid 到我发给他、还没在取回的对话里出现的私信 */
    private val outgoingState = AccountState<Map<Long, List<OutgoingMessage>>>(sessionStore, scope) { emptyMap() }
    private val outgoingKeys = AtomicLong()

    /** 站点收下私信的次数，重取对话时拿它分出哪些收下的已经在取回的对话里 */
    private val acceptances = AtomicLong()
    private val refreshing = Mutex()

    /** 不是用户在等的：未读数变了、发完私信后在后台重取 */
    private val background = SiteWork.prefetch("私信")

    /** 对方 uid 到站点收下已读的最后一条消息：取回的列表还没跟上时照样算已读，之后对方发来的新消息仍是未读 */
    private val marked = mutableMapOf<Long, Long>()

    /** 这次运行中看过或提前取过的对话，按最近用到的顺序排，超过上限时删掉最久没用的；每次变了都把一份拷贝放进 [kept] */
    private val recent = object : LinkedHashMap<Long, Chat>(CHATS_KEPT, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Long, Chat>?) = size > CHATS_KEPT
    }
    private val kept = MutableStateFlow<Map<Long, Chat>>(emptyMap())

    /** 和每个人的对话，不含系统通知，还没取到时为 null */
    val conversations: StateFlow<List<ChatSummary>?> = state.value

    /** 对话列表里系统通知那一行，还没取过列表时为 null。通知那边拿它判断系统通知有没有变 */
    internal val systemConversation: StateFlow<Conversation?> = system.value

    init {
        sessionStore.followIdentity(scope) {
            marked.clear()
            recent.clear()
            kept.value = emptyMap()
        }
        unread.followMessages(::prefetch)
    }

    /** 重新取对话列表，有没看过的消息的对话一起取好，没登录或登录已失效时什么也不做 */
    suspend fun refresh() = refreshing.withLock {
        val me = sessionStore.user?.uid ?: return@withLock
        val owner = sessionStore.identity
        val rows = site.read(NodeSeek.CONVERSATION_LIST_URL) { NodeSeek.parseConversations(it, me) }
        system.update(owner) { rows.firstOrNull { it.peer.uid == NodeSeek.SYSTEM_UID } }
        val conversations = rows.filter { row -> row.peer.uid != NodeSeek.SYSTEM_UID }.withRead()
        val summaries = coroutineScope {
            conversations.map { conversation -> async { ChatSummary(conversation, if (conversation.unread) unreadIn(conversation) else 0) } }.awaitAll()
        }
        state.update(owner) { summaries }
    }

    /** 对话列表还没取过时取一次 */
    suspend fun ensureLoaded() {
        if (conversations.value == null) refresh()
    }

    /** 有没看过的私信的对话，按对话列表的顺序；对话列表还没取过时为 null */
    internal fun unreadChats(): List<UnreadChat>? = conversations.value?.filter { it.unread != 0 }?.map { summary ->
        val peer = summary.conversation.peer
        val uid = peer.uid
        val chat = uid?.let { kept.value[it] }?.takeIf { summary.unread != null }
        UnreadChat(peer, chat?.unreadFrom(uid))
    }

    /** 和某人的私信，从旧到新，同时留在内存里。没登录时抛出 [LoginRequiredException] */
    suspend fun load(uid: Long): Chat {
        sessionStore.requireUser("登录后才能看私信")
        val owner = sessionStore.identity
        val accepted = acceptances.get()
        val chat = try {
            site.read(NodeSeek.chatUrl(uid), parse = NodeSeek::parseChat)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("取私信", e)
            throw e
        }
        if (sessionStore.identity == owner) {
            recent[uid] = chat.copy(messages = chat.messages.takeLast(CHAT_MESSAGES_KEPT))
            kept.value = recent.toMap()
            outgoingState.update(owner) { map -> map.edit(uid) { list -> list.filterNot { (it.state as? OutgoingState.Sent)?.order?.let { order -> order <= accepted } == true } } }
        }
        return chat
    }

    /** 内存里和某人的私信，取到新内容时跟着变；这次运行中没看过时为 null */
    fun chat(uid: Long): Flow<Chat?> = kept.map { it[uid] }.distinctUntilChanged()

    /** 和某人的对话页显示期间调：对方发来没看的都标成已读，一直到页面不再显示 */
    suspend fun viewing(uid: Long) {
        chat(uid).filterNotNull().collect { markViewed(uid, it) }
    }

    /** 对方发来没看的告诉站点看过了，站点收下了再在对话列表里标成已读 */
    private fun markViewed(uid: Long, chat: Chat) {
        val fresh = chat.unreadFrom(uid).map { it.id }
        if (fresh.isEmpty()) return
        val upTo = fresh.max()
        unread.reportViewed(NodeSeek.markMessagesViewed(fresh)) {
            val before = marked[uid] ?: 0
            marked[uid] = maxOf(before, upTo)
            state.update(sessionStore.identity) { list ->
                list?.map { if (it.conversation.peer.uid == uid && it.conversation.lastId <= upTo) it.read() else it }
            }
            UnreadCounts(message = fresh.count { it > before })
        }
    }

    /** 和某人对话里我发出去、还没在取回的对话里出现的私信，按发出的先后 */
    fun outgoing(uid: Long): Flow<List<OutgoingMessage>> = outgoingState.value.map { it[uid].orEmpty() }.distinctUntilChanged()

    /** 发私信：先记进这个对话（发送中），在后台发完，离开页面也不停；站点收下后重取这个对话和对话列表，没收下时留在对话里写着原因，可以 [resend] 或 [discard]。没登录时抛出 [LoginRequiredException] */
    fun send(uid: Long, text: String, markdown: Boolean) {
        val me = sessionStore.requireUser("登录后才能发私信").uid
        val owner = sessionStore.identity
        val key = outgoingKeys.incrementAndGet()
        val message = OutgoingMessage(key, ChatMessage(-key, me, viewed = true, Instant.now(), text, NodeSeek.messageBlocks(text, markdown)), markdown, OutgoingState.Sending)
        outgoingState.update(owner) { map -> map.edit(uid) { it + message } }
        deliver(owner, uid, message)
    }

    /** 重发没发出去的那条 */
    fun resend(uid: Long, key: Long) {
        val owner = sessionStore.identity
        val message = outgoingState.value.value[uid]?.firstOrNull { it.key == key && it.state is OutgoingState.Failed } ?: return
        change(owner, uid, key, OutgoingState.Sending)
        deliver(owner, uid, message)
    }

    /** 不要没发出去的那条了 */
    fun discard(uid: Long, key: Long) {
        outgoingState.update(sessionStore.identity) { map -> map.edit(uid) { list -> list.filterNot { it.key == key } } }
    }

    /** 在后台发一条：没收下时记下原因；收下后重取这个对话，没取到时它照样显示成已发出，再在后台重取对话列表 */
    private fun deliver(owner: Identity, uid: Long, message: OutgoingMessage) {
        scope.launch {
            try {
                NodeSeek.checkAccepted(site.post(NodeSeek.sendMessageRequest(uid, message.message.text, message.markdown)))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                change(owner, uid, message.key, OutgoingState.Failed(e.userMessage()))
                return@launch
            }
            change(owner, uid, message.key, OutgoingState.Sent(acceptances.incrementAndGet()))
            try {
                load(uid)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Diagnostics.failed("发私信后重取对话", e)
            }
            launch(background) { refreshAfterSending() }
        }
    }

    private fun change(owner: Identity, uid: Long, key: Long, state: OutgoingState) {
        outgoingState.update(owner) { map -> map.edit(uid) { list -> list.map { if (it.key == key) it.with(state) else it } } }
    }

    /** 改和 uid 的那一份，改完空了就去掉 */
    private fun Map<Long, List<OutgoingMessage>>.edit(uid: Long, change: (List<OutgoingMessage>) -> List<OutgoingMessage>): Map<Long, List<OutgoingMessage>> {
        val next = change(this[uid].orEmpty())
        return if (next.isEmpty()) this - uid else this + (uid to next)
    }

    /** 未读数里私信那一项变了：重新取对话列表，有没看过的消息的对话跟着取好 */
    private suspend fun prefetch() {
        try {
            withContext(background) { refresh() }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("预取私信", e)
        }
    }

    /** 失败时下次取列表再更新 */
    private suspend fun refreshAfterSending() {
        try {
            refresh()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed("发私信后更新对话列表", e)
        }
    }

    /** 对方发来、还没看的条数，从对话内容里数：内存里的对话已经取到最后一条时直接数，否则先取；取不到时为 null */
    private suspend fun unreadIn(conversation: Conversation): Int? {
        val uid = conversation.peer.uid ?: return null
        val chat = recent[uid]?.takeIf { (it.messages.lastOrNull()?.id ?: 0) >= conversation.lastId }
            ?: try {
                load(uid)
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                return null
            }
        return chat.unreadFrom(uid).size
    }

    /** 对方发来、站点说没看过、这里也还没标过的消息 */
    private fun Chat.unreadFrom(uid: Long): List<ChatMessage> {
        val markedUpTo = marked[uid] ?: 0
        return messages.filter { it.senderUid == uid && !it.viewed && it.id > markedUpTo }
    }

    private fun List<Conversation>.withRead(): List<Conversation> {
        marked.keys.retainAll(filter { it.unread }.mapTo(HashSet()) { it.peer.uid })
        return map { if (it.unread && it.lastId <= (marked[it.peer.uid] ?: 0)) it.copy(unread = false) else it }
    }
}
