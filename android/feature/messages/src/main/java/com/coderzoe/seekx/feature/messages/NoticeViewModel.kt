package com.coderzoe.seekx.feature.messages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.core.CommentNotice
import com.coderzoe.seekx.core.Notice
import com.coderzoe.seekx.core.Reaction
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.NoticeTab
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.editor.EditorSession
import com.coderzoe.seekx.editor.EditorTools
import com.coderzoe.seekx.editor.ReplyDraft
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.nameOrUid
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/** 一个通知列表：打开时把未读的标为已读，有新通知时先只显示新的；评论可以直接回复和点赞 */
internal class NoticeViewModel(private val forum: Forum, private val tab: NoticeTab) : ViewModel() {
    private val notices = forum.notices
    private val loading = Work(viewModelScope, Throwable::userMessage) { if (rows == null) error = it else showFailure(it) }
    private val replying = Work(forum.actionScope, Throwable::userMessage, ::showFailure)
    private val actions = Work(forum.actionScope, Throwable::userMessage, ::showFailure)
    private var pulled by mutableStateOf(false)

    /** 第一次没取到的原因，已经有内容时只提示一句 */
    var error by mutableStateOf<String?>(null)
        private set

    /** 列表的全部通知，还没取到时为 null */
    private var rows by mutableStateOf(notices.lists.value.notices(tab))

    /** 这一页开着时见到的还没看过的通知 */
    private var fresh by mutableStateOf(emptySet<Long>())

    /** 用户点了"查看历史消息"或者下拉过 */
    private var showingAll by mutableStateOf(false)

    /** 现在显示的通知：有新通知、还没要看全部时只有新的，还没取到时为 null */
    val shown: List<Notice>?
        get() = rows?.let { all -> if (onlyNew) all.filter { it.key in fresh } else all }

    /** 只显示了新的，下面还有历史通知可以看 */
    val hasHistory: Boolean get() = onlyNew && rows.orEmpty().any { it.key !in fresh }

    private val onlyNew: Boolean get() = !showingAll && fresh.isNotEmpty()

    /** 用户下拉刷新中，只有这时显示下拉的转圈 */
    val pulling: Boolean get() = pulled && loading.running
    val toasts = ToastState()
    /** 站点收下了赞的评论，和发出去、站点还没回话的 */
    var upvoted by mutableStateOf(emptySet<Long>())
        private set
    var upvoting by mutableStateOf(emptySet<Long>())
        private set
    var replyTo by mutableStateOf<CommentNotice?>(null)
        private set

    /** 回复用的编辑页 */
    var editor by mutableStateOf<EditorSession?>(null)
        private set
    val sending: Boolean get() = replying.running

    /** 正在回复的帖子的回复草稿，和在帖子页回复这个帖子是同一份 */
    private var replyDraft: ReplyDraft? = null

    /** 回复时上传图片、插入投票和收款码 */
    val editorTools = EditorTools(forum, viewModelScope)

    init {
        rows?.let(::see)
        viewModelScope.launch {
            notices.lists.map { it.notices(tab) }.collect { list ->
                list?.let(::see)
                rows = list
            }
        }
        if (rows == null) load()
    }

    /** 列表滑动时调用，lastVisible 是屏幕上最后一条在显示的通知里的位置，换成它在全部通知里的位置交给 [Notices] */
    fun onScrolled(lastVisible: Int) {
        val list = shown ?: return
        val row = list.getOrNull(lastVisible.coerceAtMost(list.lastIndex)) ?: return
        notices.viewing(tab, rows.orEmpty().indexOf(row).coerceAtLeast(0))
    }

    fun pull() {
        showAll()
        refresh(pulled = true)
    }

    fun showAll() {
        showingAll = true
    }

    /** 给这条评论点赞：站点收下了才标成已赞，没收下时不变 */
    fun upvote(comment: CommentNotice) {
        val id = comment.commentId
        if (id in upvoted || id in upvoting) return
        upvoting = upvoting + id
        actions.launch {
            try {
                forum.reactions.react(id, Reaction.Upvote)
                upvoted = upvoted + id
            } finally {
                upvoting = upvoting - id
            }
        }
    }

    /** 回复这条评论：用这个帖子的回复草稿，后面接上回复这一层的标记 */
    fun startReply(comment: CommentNotice) {
        val name = comment.user.name ?: return toasts.show(Toast.hint("不知道这条评论作者的名字，不能回复"))
        val postId = comment.floor.postId
        val draft = replyDraft?.takeIf { it.postId == postId } ?: ReplyDraft(forum.drafts, postId, viewModelScope).also {
            replyDraft?.close()
            replyDraft = it
        }
        viewModelScope.launch {
            draft.reply(comment.floor.floor, name)
            replyTo = comment
            editor = EditorSession("回复 $name", draft.text, postId, listOfNotNull(comment.user.uid?.let { name to it }).toMap())
        }
    }

    fun closeReply() {
        editor = null
        replyDraft?.flush()
    }

    fun sendReply() {
        val target = replyTo ?: return
        val draft = replyDraft ?: return
        val panel = editor
        replying.start {
            val text = draft.text.text.toString()
            forum.replies.send(target.floor.postId, text)
            draft.sent(text)
            if (editor === panel) editor = null
            toasts.show(Toast.done("已回复 ${nameOrUid(target.user.name, target.user.uid)}"))
        }
    }

    override fun onCleared() {
        replyDraft?.flush()
    }

    private fun showFailure(reason: String) {
        toasts.show(Toast.failed(reason))
    }

    /** 第一次取，没取到时重试也是它 */
    fun load() = refresh(pulled = false)

    private fun refresh(pulled: Boolean) {
        this.pulled = pulled
        error = null
        loading.start { notices.refresh() }
    }

    /** 列表里第一次见到的没看过的通知：记成新的，再标为已读 */
    private fun see(list: List<Notice>) {
        val unread = list.filter { !it.viewed && it.key !in fresh }
        if (unread.isEmpty()) return
        fresh = fresh + unread.map { it.key }
        notices.markViewed(unread)
    }
}
