package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.core.SiteRequest
import com.coderzoe.seekx.core.SubmitResult

/** 回复：回帖、编辑自己的楼层和主楼。站点拒绝时抛出 SiteRefusal */
class Replies internal constructor(private val site: SiteClient) {
    suspend fun send(postId: Long, content: String): SubmitResult = submit(NodeSeek.newCommentRequest(postId, content))

    suspend fun editComment(commentId: Long, content: String): SubmitResult = submit(NodeSeek.editCommentRequest(commentId, content))

    /** 编辑主楼，站点要求同时带上标题和阅读权限 */
    suspend fun editPost(postId: Long, title: String, readLimit: ReadLimit?, content: String): SubmitResult =
        submit(NodeSeek.editPostRequest(postId, title, readLimit, content))

    private suspend fun submit(request: SiteRequest): SubmitResult = NodeSeek.parseSubmit(site.post(request))
}
