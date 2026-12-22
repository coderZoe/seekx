package com.coderzoe.seekx.feature.post

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.data.Draft
import com.coderzoe.seekx.data.DraftTarget
import com.coderzoe.seekx.data.Drafts
import com.coderzoe.seekx.data.Replies
import com.coderzoe.seekx.editor.DraftKeeper
import com.coderzoe.seekx.editor.EditorSession
import com.coderzoe.seekx.editor.ReplyDraft
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 打开的编辑面板：回复这个帖子，或者编辑自己的一层 */
internal sealed interface ComposerTarget {
    val session: EditorSession

    class Reply(override val session: EditorSession) : ComposerTarget

    /** keeper 把这一层的草稿随写随存 */
    class Edit(override val session: EditorSession, val comment: Comment, val keeper: DraftKeeper) : ComposerTarget
}

/** 回复和编辑楼层（主楼的编辑是整页，见 [PostEditor]），回复用这个帖子的回复草稿，编辑按那一层存草稿 */
internal class ReplyComposer(
    private val replies: Replies,
    private val drafts: Drafts,
    private val postId: Long,
    private val feed: PostFeed,
    private val actions: Work,
    private val scope: CoroutineScope,
) {
    private val replyDraft = ReplyDraft(drafts, postId, scope)

    var target by mutableStateOf<ComposerTarget?>(null)
        private set
    var submitting by mutableStateOf(false)
        private set

    /** 打开回复草稿 */
    fun compose() = openReply { replyDraft.ready() }

    /** 草稿里加上回复 name 在 floor 层的标记再打开，标题仍是"回复帖子"：草稿里可能已经回了好几层 */
    fun reply(floor: Int, name: String) = openReply { replyDraft.reply(floor, name) }

    /** 草稿里加上这一层的引用再打开 */
    fun quote(comment: Comment) = openReply { replyDraft.quote(comment) }

    /** 编辑自己的一层：有这一层的草稿就接着改，没有（或者在别处改过了）就从现在的原文开始 */
    fun edit(comment: Comment) {
        putAway()
        val text = TextFieldState()
        val keeper = DraftKeeper(drafts, DraftTarget.Edit(comment.id), title = null, text = text, original = Draft(null, comment.markdown), scope = scope)
        scope.launch {
            keeper.awaitFilled()
            target = ComposerTarget.Edit(EditorSession("编辑 #${comment.floor}", text, postId, feed.uids), comment, keeper)
        }
    }

    fun close() {
        putAway()
        target = null
    }

    /** 页面要走了：没发出去的马上存 */
    fun flush() {
        replyDraft.flush()
        (target as? ComposerTarget.Edit)?.keeper?.flush()
    }

    fun submit() {
        val current = target ?: return
        val text = current.session.text.text.toString()
        submitting = true
        actions.launch {
            try {
                val floor = when (current) {
                    is ComposerTarget.Reply -> {
                        val published = replies.send(postId, text)
                        replyDraft.sent(text)
                        published.floor
                    }
                    is ComposerTarget.Edit -> {
                        replies.editComment(current.comment.id, text)
                        current.keeper.sent()
                        current.comment.floor
                    }
                }
                if (target === current) target = null
                if (floor != null) feed.reloadFloor(floor) else feed.reloadEnd()
            } finally {
                submitting = false
            }
        }
    }

    private fun openReply(prepare: suspend () -> Unit) {
        putAway()
        scope.launch {
            prepare()
            target = ComposerTarget.Reply(EditorSession("回复帖子", replyDraft.text, postId, feed.uids))
        }
    }

    /** 面板里正在写的马上存，编辑的那一层之后不再存 */
    private fun putAway() {
        when (val current = target) {
            is ComposerTarget.Reply -> replyDraft.flush()
            is ComposerTarget.Edit -> current.keeper.close()
            null -> Unit
        }
    }
}
