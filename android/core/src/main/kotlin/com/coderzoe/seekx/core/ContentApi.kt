package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObjectBuilder
import kotlinx.serialization.json.put

private const val NEW_COMMENT = "new-comment"
private const val EDIT_COMMENT = "edit-comment"
private const val EDIT_DISCUSSION = "edit-discussion"
private const val NEW_DISCUSSION = "new-discussion"
private const val CSRF_HEADER = "csrf-token"
private const val CSRF_LENGTH = 16
private const val CSRF_CHARS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

/** floor 是发布后所在的楼层 */
data class SubmitResult(val floor: Int?)

/** 站点的内容接口：发评论、编辑评论和主楼、发新帖，请求和网页编辑器发出的一致 */
internal object ContentApi {
    private val REDIRECT_FLOOR = Regex("#(\\d+)$")

    fun newRequest(postId: Long, content: String) = request(NEW_COMMENT) {
        put("content", content)
        put("mode", NEW_COMMENT)
        put("postId", postId)
    }

    fun editRequest(commentId: Long, content: String) = request(EDIT_COMMENT) {
        put("content", content)
        put("mode", EDIT_COMMENT)
        put("commentId", commentId)
    }

    fun editPostRequest(postId: Long, title: String, readLimit: ReadLimit?, content: String) = request(EDIT_DISCUSSION) {
        put("content", content)
        put("mode", EDIT_DISCUSSION)
        put("title", title)
        put("postId", postId)
        put("rank", ReadLimit.rankOf(readLimit))
    }

    /** 新帖：标题、板块（分区的代号）、阅读限制和正文，字段的先后照网页 */
    fun newPostRequest(title: String, category: String, readLimit: ReadLimit?, content: String) = request(NEW_DISCUSSION) {
        put("content", content)
        put("mode", NEW_DISCUSSION)
        put("title", title)
        put("category", category)
        put("rank", ReadLimit.rankOf(readLimit))
    }

    fun submitted(text: String): SubmitResult {
        val redirect = Responses.accepted(text).str("redirectHash")
        return SubmitResult(redirect?.let { REDIRECT_FLOOR.find(it)?.groupValues?.get(1)?.toIntOrNull() })
    }

    /** 发新帖成功后新帖的 id：网页跳到站点回的 redirect（新帖的地址），从里面取；认不出时为 null */
    fun published(text: String): Long? =
        Responses.accepted(text).str("redirect")?.let(Posts::link)?.postId

    private fun request(mode: String, fields: JsonObjectBuilder.() -> Unit) = SiteRequest(
        path = "/api/content/$mode",
        body = Requests.json(fields),
        headers = mapOf(CSRF_HEADER to (1..CSRF_LENGTH).map { CSRF_CHARS.random() }.joinToString("")),
    )
}
