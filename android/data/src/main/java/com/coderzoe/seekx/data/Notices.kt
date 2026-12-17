package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.CommentNotice
import com.coderzoe.seekx.core.Conversation
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Notice
import com.coderzoe.seekx.core.SystemNotice
import com.coderzoe.seekx.core.UnreadCounts
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** 消息页里的通知列表 */
enum class NoticeTab { Reactions, Following, Comments, System }

/** 通知现在的样子，都按时间从新到旧，null 表示还没取到 */
class NoticeLists internal constructor(
    internal val system: List<SystemNotice>? = null,
    internal val comments: List<CommentNotice>? = null,
) {
    /** 系统通知和评论、@ 都取到过 */
    val loaded: Boolean get() = system != null && comments != null

    /** 系统通知那一栏：站点别的通知，原样显示 */
    val others: List<SystemNotice.Other>? get() = system?.filterIsInstance<SystemNotice.Other>()

    /** 一个通知列表里的通知 */
    fun notices(tab: NoticeTab): List<Notice>? = when (tab) {
        NoticeTab.Reactions -> system?.filter { it is SystemNotice.CommentReacted || it is SystemNotice.PostReacted }
        NoticeTab.Following -> system?.filterIsInstance<SystemNotice.NewPost>()
        NoticeTab.Comments -> comments
        NoticeTab.System -> others
    }

    /** 一个通知列表里没看过的条数 */
    fun unread(tab: NoticeTab): Int = notices(tab).orEmpty().count { !it.viewed }

    internal fun copy(system: List<SystemNotice>? = this.system, comments: List<CommentNotice>? = this.comments) = NoticeLists(system, comments)
}

/** 这条通知要显示的楼层，通知本身带全内容时为 null */
private fun Notice.wantedFloor(): WantedFloor? = when (this) {
    is CommentNotice -> WantedFloor(floor, time)
    is SystemNotice.CommentReacted -> WantedFloor(floor, time)
    is SystemNotice.NewPost -> WantedFloor(floor, time)
    is SystemNotice.PostReacted, is SystemNotice.Other -> null
}

/** 通知：赞和鸡腿、关注的人发的帖子、评论和 @、系统通知，看过的标为已读，以及通知里显示的楼层内容；回复或 @我的未读数变了时重取评论和 @，私信的未读数变了、私信那边重取完对话列表后，系统通知那一行对不上时重取系统通知 */
class Notices internal constructor(
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    private val floors: FloorSnippets,
    private val unread: Unread,
    private val systemConversation: StateFlow<Conversation?>,
    private val scope: CoroutineScope,
) {
    private val state = AccountState(sessionStore, scope) { NoticeLists() }
    private val refreshingSystem = Mutex()
    private val refreshingComments = Mutex()

    /** 不是用户在等的：未读数或系统通知那一行变了时在后台重取 */
    private val background = SiteWork.prefetch("通知")

    /** 站点收下了已读的通知：取回的列表还没跟上时照样算已读，站点也显示已读后就不再记 */
    private val markedSystem = mutableSetOf<Long>()
    private val markedComments = mutableSetOf<Long>()

    /** 每个通知列表要取楼层内容的条数：滑到哪一批，就取到那一批和下一批 */
    private val reading = mutableMapOf<NoticeTab, Int>()

    /** 楼主在自己帖子里看到、还没告诉站点的楼层（评论编号），站点收下了的，和等着发的那一次 */
    private val seenFloors = mutableSetOf<Long>()
    private val toldFloors = mutableSetOf<Long>()
    private var tellingFloors: Job? = null

    val lists: StateFlow<NoticeLists> = state.value

    /** 通知里的楼层内容 */
    val contents: StateFlow<FloorContents> = floors.contents

    /** 跟着未读数重取：私信那边先登记，私信的未读数变了时它先重取对话列表，这里再看系统通知那一行 */
    init {
        followAccount()
        unread.followComments { prefetch("预取评论通知", ::refreshComments) { it.comments } }
        unread.followMessages {
            if (systemConversation.value?.let(::systemOutdated) == true) prefetch("预取系统通知", ::refreshSystem) { it.system }
        }
    }

    /** 两个列表还没都取过时取一次 */
    suspend fun ensureLoaded() {
        if (!lists.value.loaded) refresh()
    }

    /** 依次取系统通知和评论、@，每取到一种就更新；没登录时什么也不做 */
    suspend fun refresh() {
        refreshSystem()
        refreshComments()
    }

    /** 通知列表打开着、滑到了第 lastVisible 条（从 0 数）：去取这一批和下一批通知里缺的楼层内容 */
    fun viewing(tab: NoticeTab, lastVisible: Int) {
        reading[tab] = maxOf(reading[tab] ?: 0, ((lastVisible + NOTICE_FLOOR_LOOKAHEAD) / NOTICE_FLOOR_BATCH + 1) * NOTICE_FLOOR_BATCH)
        requestFloors(tab)
    }

    /** 这些通知看过了：告诉站点，站点收下了再在列表里标成已读 */
    fun markViewed(notices: List<Notice>) {
        val system = notices.filterIsInstance<SystemNotice>()
        val comments = notices.filterIsInstance<CommentNotice>()
        if (system.isNotEmpty()) markSystemViewed(system.map { it.id })
        if (comments.isNotEmpty()) markCommentsViewed(comments)
    }

    /** 在 op 的帖子里看到了这些楼层：我是楼主时，和网页一样告诉站点这些楼层里回复我的通知看过了，攒够 [SEEN_FLOOR_BATCH] 层或 [SEEN_FLOOR_SETTLE_MS] 内没再看到新楼层时一起发；不是楼主、没登录时什么也不做 */
    fun floorsSeen(op: Long?, floors: List<Comment>) {
        val me = sessionStore.user?.uid ?: return
        if (op != me) return
        val fresh = floors.filter { it.author.user.uid != me && it.id !in toldFloors }.map { it.id }
        if (!seenFloors.addAll(fresh)) return
        tellingFloors?.cancel()
        tellingFloors = if (seenFloors.size >= SEEN_FLOOR_BATCH) {
            tellFloorsSeen()
            null
        } else {
            scope.launch {
                delay(SEEN_FLOOR_SETTLE_MS)
                tellFloorsSeen()
            }
        }
    }

    /** 把攒下的楼层告诉站点；站点收下后，回复的未读数减掉这些楼层上还没看的回复通知，列表里只把回复我的通知标成已读 */
    private fun tellFloorsSeen() {
        val ids = seenFloors - toldFloors
        seenFloors.clear()
        if (ids.isEmpty()) return
        unread.reportViewed(NodeSeek.markFloorRepliesViewed(ids.toList())) {
            val newly = ids - toldFloors
            toldFloors += newly
            val replies = lists.value.comments.orEmpty().filter { it.replyId != null && !it.viewed && it.commentId in newly }
            val onlyReplies = replies.filter { it.mentionId == null }
            if (onlyReplies.isNotEmpty()) {
                markedComments += onlyReplies.map { it.commentId }
                state.update(sessionStore.identity) { lists -> lists.copy(comments = lists.comments?.withReadComments()) }
            }
            UnreadCounts(reply = replies.size)
        }
    }

    /** 跟着登录的账号走：换了账号或退出时清掉已读标记和要取的条数，楼层内容换成这个账号存的 */
    private fun followAccount() = sessionStore.followIdentity(scope) { who ->
        markedSystem.clear()
        markedComments.clear()
        reading.clear()
        tellingFloors?.cancel()
        seenFloors.clear()
        toldFloors.clear()
        floors.switchTo(who.uid)
    }

    private suspend fun refreshSystem() = refreshingSystem.withLock {
        if (sessionStore.user == null) return@withLock
        val owner = sessionStore.identity
        val system = site.read(NodeSeek.chatUrl(NodeSeek.SYSTEM_UID), parse = NodeSeek::parseSystemNotices)
        state.update(owner) { it.copy(system = system.asReversed().withReadSystem()) }
        reading.keys.forEach(::requestFloors)
    }

    private suspend fun refreshComments() = refreshingComments.withLock {
        if (sessionStore.user == null) return@withLock
        val owner = sessionStore.identity
        val comments = site.read(listOf(NodeSeek.REPLY_LIST_URL, NodeSeek.MENTION_LIST_URL)) { (replies, mentions) ->
            NodeSeek.parseCommentNotices(replies, mentions)
        }
        state.update(owner) { it.copy(comments = comments.withReadComments()) }
        reading.keys.forEach(::requestFloors)
    }

    /** 在后台用 refresh 重取一种通知，part 是取到的那种里的通知，没看过的楼层内容也取完才返回，点进来时内容已经在了 */
    private suspend fun prefetch(what: String, refresh: suspend () -> Unit, part: (NoticeLists) -> List<Notice>?) {
        try {
            withContext(background) { refresh() }
            floors.fetch(part(lists.value).orEmpty().filterNot { it.viewed }.mapNotNull { it.wantedFloor() })
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Diagnostics.failed(what, e)
        }
    }

    /** 私信列表里系统通知那一行和这里的对不上：有了更新的一条，或者最新一条的已读不一样；还没取过系统通知时，那一行有没看过的才算 */
    private fun systemOutdated(row: Conversation): Boolean {
        val system = lists.value.system ?: return row.unread
        val newest = system.firstOrNull() ?: return row.lastId > 0
        return row.lastId > newest.id || row.unread == newest.viewed
    }

    private fun markSystemViewed(ids: List<Long>) {
        val fresh = ids.filterNot { it in markedSystem }
        if (fresh.isEmpty()) return
        unread.reportViewed(NodeSeek.markMessagesViewed(fresh)) {
            val newly = fresh.filterNot { it in markedSystem }
            markedSystem += newly
            state.update(sessionStore.identity) { lists -> lists.copy(system = lists.system?.withReadSystem()) }
            UnreadCounts(message = newly.size)
        }
    }

    private fun markCommentsViewed(notices: List<CommentNotice>) {
        val fresh = notices.filterNot { it.commentId in markedComments }
        if (fresh.isEmpty()) return
        val replies = fresh.mapNotNull { it.replyId }
        val mentions = fresh.mapNotNull { it.mentionId }
        val requests = listOfNotNull(
            NodeSeek.markRepliesViewed(replies).takeIf { replies.isNotEmpty() },
            NodeSeek.markMentionsViewed(mentions).takeIf { mentions.isNotEmpty() },
        )
        unread.reportViewed(*requests.toTypedArray()) {
            val newly = fresh.filterNot { it.commentId in markedComments }
            markedComments += newly.map { it.commentId }
            state.update(sessionStore.identity) { lists -> lists.copy(comments = lists.comments?.withReadComments()) }
            UnreadCounts(atMe = newly.count { it.mentionId != null }, reply = newly.count { it.replyId != null })
        }
    }

    private fun requestFloors(tab: NoticeTab) {
        val count = reading[tab] ?: return
        val notices = lists.value.notices(tab) ?: return
        floors.request(notices.take(count).mapNotNull { it.wantedFloor() })
    }

    private fun List<SystemNotice>.withReadSystem(): List<SystemNotice> {
        markedSystem.retainAll(filterNot { it.viewed }.mapTo(HashSet()) { it.id })
        return map { if (it.id in markedSystem) it.markedViewed() else it }
    }

    private fun List<CommentNotice>.withReadComments(): List<CommentNotice> {
        markedComments.retainAll(filterNot { it.viewed }.mapTo(HashSet()) { it.commentId })
        return map { if (it.commentId in markedComments) it.copy(viewed = true) else it }
    }

    private fun SystemNotice.markedViewed(): SystemNotice = when (this) {
        is SystemNotice.CommentReacted -> copy(viewed = true)
        is SystemNotice.PostReacted -> copy(viewed = true)
        is SystemNotice.NewPost -> copy(viewed = true)
        is SystemNotice.Other -> copy(viewed = true)
    }
}
