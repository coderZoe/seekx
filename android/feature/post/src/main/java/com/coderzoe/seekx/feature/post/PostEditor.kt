package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.data.Draft
import com.coderzoe.seekx.data.DraftTarget
import com.coderzoe.seekx.data.Drafts
import com.coderzoe.seekx.data.Replies
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.editor.DraftKeeper
import com.coderzoe.seekx.editor.EditorSession
import com.coderzoe.seekx.editor.FeeConfirm
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** 一次编辑主楼：标题、正文和阅读限制，originalLimit 是打开时的阅读限制 */
internal class PostEditing(
    val comment: Comment,
    val title: TextFieldState,
    val session: EditorSession,
    val originalLimit: ReadLimit?,
    val keeper: DraftKeeper,
) {
    var readLimit by mutableStateOf(originalLimit)
}

/** 编辑主楼的整页，照网页能改标题、正文和阅读限制（选项是 readLimits）；草稿按这一层存，标题一起存 */
internal class PostEditor(
    private val replies: Replies,
    private val drafts: Drafts,
    private val postId: Long,
    private val feed: PostFeed,
    private val scope: CoroutineScope,
    actionScope: CoroutineScope,
    val readLimits: StateFlow<List<ReadLimit?>>,
) {
    var editing by mutableStateOf<PostEditing?>(null)
        private set

    /** 改成私有前的扣费确认 */
    val fee = FeeConfirm()

    val toasts = ToastState()

    private val sending = Work(actionScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }

    val submitting: Boolean get() = sending.running

    /** 打开编辑：有主楼的草稿就接着改，没有（或者在别处改过了）就从现在的标题和正文开始 */
    fun open(comment: Comment) {
        val original = Draft(checkNotNull(feed.content.title) { "能点编辑时页面已经取到，标题一定有" }, comment.markdown)
        val title = TextFieldState()
        val text = TextFieldState()
        val keeper = DraftKeeper(drafts, DraftTarget.Edit(comment.id), title, text, original, scope)
        scope.launch {
            keeper.awaitFilled()
            editing = PostEditing(comment, title, EditorSession(title = "", text = text, postId = postId, people = feed.uids), feed.content.readLimit, keeper)
        }
    }

    /** 关掉没发出去：马上存草稿 */
    fun close() {
        editing?.keeper?.close()
        editing = null
    }

    /** 页面要走了：没发出去的马上存 */
    fun flush() {
        editing?.keeper?.flush()
    }

    fun submit() {
        val current = editing ?: return
        val problem = NodeSeek.editPostProblem(current.title.text.toString())
        if (problem != null) {
            toasts.show(Toast.hint(problem))
            return
        }
        fee.check(NodeSeek.editPostFee(current.originalLimit, current.readLimit)) { send(current) }
    }

    private fun send(current: PostEditing) = sending.start {
        replies.editPost(postId, current.title.text.toString(), current.readLimit, current.session.text.text.toString())
        current.keeper.sent()
        if (editing === current) editing = null
        feed.reloadFloor(current.comment.floor)
    }
}
