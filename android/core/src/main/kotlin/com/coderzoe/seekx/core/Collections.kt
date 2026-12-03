package com.coderzoe.seekx.core

import kotlinx.serialization.json.put

private const val ADDED = "added"
private const val POSTS = "collections"

data class CollectResult(val collected: Boolean, val count: Int?)

/** 我的收藏：收藏的帖子，收藏和取消收藏。站点只给登录的账号自己看 */
internal object Collections {
    fun listUrl(page: Int) = siteApi("/api/statistics/list-collection?page=$page")

    fun posts(text: String, page: Int): Page<MemberPost, Int> = openEndedPage(Responses.accepted(text).items(POSTS).mapNotNull(Members::post), page)

    fun request(postId: Long, collected: Boolean) = SiteRequest(
        path = "/api/statistics/collection",
        body = Requests.json {
            put("postId", postId)
            put("action", if (collected) Requests.ADD else Requests.REMOVE)
        },
    )

    fun result(text: String): CollectResult {
        val json = Responses.accepted(text)
        return CollectResult(json.str("message") == ADDED, json.int("postCollectionCount"))
    }
}
