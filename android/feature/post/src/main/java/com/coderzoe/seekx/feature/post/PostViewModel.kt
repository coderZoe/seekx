package com.coderzoe.seekx.feature.post

import androidx.compose.runtime.snapshotFlow
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.Reaction
import com.coderzoe.seekx.data.BlockedReplies
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.editor.EditorTools
import com.coderzoe.seekx.ui.ImageSizes
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/** 帖子页：把楼层数据、表态、回复组合起来，并管理页面提示。内容第一次取到时记进浏览历史 */
internal class PostViewModel(
    private val forum: Forum,
    private val postId: Long,
    title: String?,
    listedCount: Int?,
    initialFloor: Int?,
) : ViewModel(), FloorActions {
    val toasts = ToastState()

    private val actions = Work(forum.actionScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }

    val feed = PostFeed(forum.posts, postId, title, listedCount, viewModelScope, ::listed, toasts::show)
    val reactions = PostReactions(forum.reactions, forum.collections, postId, feed, actions, toasts::show)
    val composer = ReplyComposer(forum.replies, forum.drafts, postId, feed, actions, viewModelScope)

    /** 编辑主楼：整页，能改标题和阅读限制 */
    val postEditor = PostEditor(
        replies = forum.replies,
        drafts = forum.drafts,
        postId = postId,
        feed = feed,
        scope = viewModelScope,
        actionScope = forum.actionScope,
        readLimits = forum.newPosts.readLimits,
    )

    /** 把自己的帖子设为私有 */
    val privacy = PostPrivacy(forum.replies, postId, feed, actions, toasts::show)

    /** 回复和编辑时上传图片、插入投票、收款码和抽奖，关掉编辑页后没做完的照样做完 */
    val editorTools = EditorTools(forum, viewModelScope)

    /** 帖子里的投票 */
    val votes = PostVotes(forum.votes, viewModelScope, actions)

    /** 帖子里的收款码 */
    val payments = PostPayments(forum.payments, viewModelScope, forum.actionScope)

    /** 一楼正文下面的交易风险提醒 */
    val riskAlert = PostRiskAlert(forum.levels, feed, viewModelScope)

    /** 正文里图片和表情的原始尺寸，滑回来时不用等图片加载就能占好位置 */
    val imageSizes = ImageSizes()

    val onlyOp = OnlyOp(feed, viewModelScope)

    init {
        feed.open(initialFloor)
        viewModelScope.launch {
            val content = snapshotFlow { feed.content }.first { it.loaded }
            content.title?.let { title -> forum.history.record(postId, title, content.categoryName, content.readLimit, content.op) }
        }
    }

    /** 这一层在不在列表里：屏蔽的人的楼层，设置里选了不显示时不在 */
    private fun listed(comment: Comment): Boolean =
        FloorVisibility(forum.blocks.list.value, forum.settings.blockedReplies.value == BlockedReplies.Folded, unfolded = emptySet()).listed(comment)

    /** 屏幕上出现了这些楼层：我是楼主时，这些楼层里回复我的通知算看过了（见 [com.coderzoe.seekx.data.Notices.floorsSeen]） */
    fun floorsSeen(floors: List<Comment>) = forum.notices.floorsSeen(feed.content.op?.uid, floors)

    /** 用户要跳到本帖的某一层，只看楼主时不能跳，提示一句 */
    fun jumpTo(floor: Int) {
        if (onlyOp.on) toasts.show(Toast.hint("只看楼主时不能跳楼层")) else feed.jumpTo(floor)
    }

    override fun isMine(comment: Comment) = forum.login.session.value.isMe(comment.author.user.uid)

    override val writable: Boolean get() = !feed.content.locked || forum.login.session.value.user?.admin == true

    override fun react(comment: Comment, reaction: Reaction) = reactions.react(comment, reaction)

    override fun reacting(comment: Comment, reaction: Reaction) = reactions.reacting(comment, reaction)

    override fun quote(comment: Comment) = named(comment, "引用") { composer.quote(comment) }

    override fun reply(comment: Comment) = named(comment, "回复") { composer.reply(comment.floor, it) }

    /** 主楼是整页编辑，别的楼层是编辑面板 */
    override fun edit(comment: Comment) = if (comment.floor == 0) postEditor.open(comment) else composer.edit(comment)

    /** 帖子是我发的，并且还能编辑（锁帖后只有管理员能动） */
    val ownPost: Boolean get() = writable && forum.login.session.value.isMe(feed.content.op?.uid)

    /** 右上角菜单里的编辑帖子：主楼还没取到时先取 */
    fun editPost() = actions.start { postEditor.open(feed.mainFloor()) }

    /** 回复和引用要在草稿里写上这一层作者的名字，不知道名字时提示一句 */
    private fun named(comment: Comment, action: String, then: (String) -> Unit) {
        val name = comment.author.user.name
        if (name == null) toasts.show(Toast.hint("不知道这一层作者的名字，不能$action")) else then(name)
    }

    override fun onCleared() {
        composer.flush()
        postEditor.flush()
    }
}
