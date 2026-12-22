package com.coderzoe.seekx.editor

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.DraftTarget
import com.coderzoe.seekx.data.Drafts
import kotlinx.coroutines.CoroutineScope

/** 回复一个帖子的草稿：每个帖子一份，接着上次没发出去的写；回复、引用某一层时在后面接上站点按钮写入的标记 */
class ReplyDraft(drafts: Drafts, val postId: Long, scope: CoroutineScope) {
    val text = TextFieldState()
    private val keeper = DraftKeeper(drafts, DraftTarget.Reply(postId), title = null, text = text, original = null, scope = scope)

    /** 等上次没发出去的草稿填进 [text]，打开编辑框之前调用 */
    suspend fun ready() = keeper.awaitFilled()

    /** 接上回复 floor 层的标记 */
    suspend fun reply(floor: Int, name: String) {
        ready()
        text.setTextAndPlaceCursorAtEnd(NodeSeek.withReply(text.text.toString(), postId, floor, name))
    }

    /** 接上这一层的引用 */
    suspend fun quote(comment: Comment) {
        ready()
        text.setTextAndPlaceCursorAtEnd(NodeSeek.withQuote(text.text.toString(), postId, comment))
    }

    /** 马上存 */
    fun flush() = keeper.flush()

    /** 不再回复这个帖子：马上存，之后不再存 */
    fun close() = keeper.close()

    /** published 发出去了：从草稿里去掉，等站点回话时接着写的留下，之后接着能回复 */
    fun sent(published: String) {
        text.setTextAndPlaceCursorAtEnd(text.text.toString().removePrefix(published).trimStart())
        keeper.flush()
    }
}
