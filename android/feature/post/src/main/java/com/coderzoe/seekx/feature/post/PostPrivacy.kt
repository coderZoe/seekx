package com.coderzoe.seekx.feature.post

import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.data.Replies
import com.coderzoe.seekx.editor.FeeConfirm
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.Work

/** 把自己的帖子设为私有，照网页：标题和正文不动，阅读限制改成私有；公开帖子改成私有先确认扣费，改好后重取主楼那一页 */
internal class PostPrivacy(
    private val replies: Replies,
    private val postId: Long,
    private val feed: PostFeed,
    private val work: Work,
    private val toast: (Toast) -> Unit,
) {
    /** 扣费确认 */
    val fee = FeeConfirm()

    /** 已经是私有时不能再设 */
    val available: Boolean get() = feed.content.readLimit != ReadLimit.Private

    fun makePrivate() {
        val title = feed.content.title ?: return
        fee.check(NodeSeek.editPostFee(feed.content.readLimit, ReadLimit.Private)) {
            work.start {
                val main = feed.mainFloor()
                replies.editPost(postId, title, ReadLimit.Private, main.markdown)
                toast(Toast.done("已设为私有"))
                feed.reloadFloor(main.floor)
            }
        }
    }
}
