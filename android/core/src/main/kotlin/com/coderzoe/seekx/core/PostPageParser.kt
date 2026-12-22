package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import org.jsoup.Jsoup
import org.jsoup.nodes.Document

/** 解析帖子页：楼层数据来自内嵌 JSON，正文来自站点渲染好的 HTML，两者用 commentId 对应 */
internal object PostPageParser {
    fun parse(html: String): PostPage? {
        val post = PageConfig.read(html)?.get("postData") as? JsonObject ?: return null
        val postId = post.long("postId") ?: return null
        val doc = Jsoup.parse(html, NodeSeek.BASE_URL)
        val content = ContentParser(postId)
        return PostPage(
            id = postId,
            title = post.str("title").orEmpty(),
            op = (post["op"] as? JsonObject)?.let { op -> op.long("uid")?.let { SiteUser(it, op.str("name")) } },
            category = post.str("category"),
            categoryName = post.str("categoryWord"),
            views = post.str("views")?.toIntOrNull(),
            page = post.int("postPage") ?: 1,
            pageCount = post.int("postPageCount") ?: 1,
            collectionCount = post.int("collectionCount") ?: 0,
            collected = post.bool("collected") ?: false,
            award = post.flag("award"),
            locked = post.flag("locked"),
            readLimit = ReadLimit.of(post.int("rank") ?: 0),
            comments = (post["comments"] as? JsonArray).orEmpty().mapNotNull { item ->
                (item as? JsonObject)?.let { parseComment(it, doc, content) }
            }.distinctBy { it.id },
        )
    }

    private fun parseComment(json: JsonObject, doc: Document, content: ContentParser): Comment? {
        val id = json.long("commentId") ?: return null
        val poster = json["poster"] as? JsonObject ?: return null
        val time = json["time"] as? JsonObject
        val article = doc.selectFirst(".content-item[data-comment-id=$id] article.post-content") ?: return null
        return Comment(
            id = id,
            floor = json.int("floorIndex") ?: return null,
            hot = json.bool("hot") ?: false,
            pinned = json.bool("pined") ?: false,
            author = Author(
                user = SiteUser(poster.long("uid"), poster.str("name")),
                isOp = poster.bool("isOp") ?: false,
                roles = parseRoles(poster.items("roles")),
            ),
            createdAt = time?.str("createdDate")?.let(::parseInstant),
            editedAt = time?.str("editedDate")?.let(::parseInstant),
            markdown = json.str("markdown").orEmpty(),
            upvoted = json.bool("upvoted") ?: false,
            liked = json.bool("liked") ?: false,
            disliked = json.bool("disliked") ?: false,
            upvoteCount = json.int("upvoteCount") ?: 0,
            likeCount = json.int("likeCount") ?: 0,
            dislikeCount = json.int("dislikeCount") ?: 0,
            body = content.parse(article),
            signature = json.str("signature")?.takeIf { it.isNotBlank() }?.let { html ->
                content.parseBlocks(Jsoup.parseBodyFragment(html, NodeSeek.BASE_URL).body()).flatInlines()
            }.orEmpty(),
        )
    }

}
