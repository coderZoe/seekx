package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import org.jsoup.Jsoup
import org.jsoup.nodes.Element

/** 解析帖子列表 HTML，首页、分区、搜索是同一种结构 */
internal object PostListParser {

    /** 第 page 页，网页显示着的翻页栏里有"下一页"时才有下一页；网页搜不到时把翻页栏藏起来，里面照样有"下一页" */
    fun parse(html: String, page: Int): PostListPage {
        val doc = Jsoup.parse(html, NodeSeek.BASE_URL)
        return PostListPage(
            items = doc.select("ul.post-list > li.post-list-item").mapNotNull(::parseItem),
            next = (page + 1).takeIf { doc.select(".nsk-pager").any { it.shown() && it.selectFirst("a[rel=next]") != null } },
            rotating = PageConfig.read(html)?.let(::rotating).orEmpty(),
        )
    }

    /** 网页没把它藏起来（网页用 display:none 藏） */
    private fun Element.shown() = !attr("style").replace(" ", "").contains("display:none")

    /** 列表里的一条，连同标题后面的置顶、精品、只读、阅读等级标记 */
    private fun parseItem(item: Element): PostSummary? {
        val link = item.selectFirst(".post-title a[href]") ?: return null
        val id = Posts.link(link.attr("href"))?.postId ?: return null
        val author = item.selectFirst(".info-author a")
        val title = item.selectFirst(".post-title")
        return PostSummary(
            id = id,
            title = link.text().trim(),
            authorName = author?.text()?.trim()?.takeIf { it.isNotEmpty() },
            authorUid = item.selectFirst("img[data-uid]")?.attr("data-uid")?.toLongOrNull()
                ?: author?.attr("href")?.let(Members::spaceLink),
            views = item.selectFirst(".info-views span")?.text()?.trim()?.toIntOrNull(),
            comments = item.selectFirst(".info-comments-count span")?.text()?.trim()?.toIntOrNull(),
            lastActive = item.selectFirst(".info-last-comment-time time[datetime]")?.attr("datetime")
                ?.let(::parseInstant),
            categoryName = item.selectFirst(".post-info a[href^=/categories/]")?.text()?.trim(),
            pinned = title?.selectFirst(".pined, [title=置顶]") != null,
            award = title?.selectFirst("a[href=\"/award\"]") != null,
            locked = title?.selectFirst(".nsk-badge.read-only") != null,
            readLimit = title?.selectFirst("use[href=\"#lock\"]")?.closest("span")?.text()?.trim()?.toIntOrNull()?.let(ReadLimit::of),
        )
    }

    /** 页面内嵌数据里的轮播置顶帖，网页把它们放在列表上面轮流显示 */
    private fun rotating(config: JsonObject): List<PostSummary> =
        (config["rotateTopics"] as? JsonArray).orEmpty().mapNotNull { item ->
            val topic = item as? JsonObject ?: return@mapNotNull null
            val op = topic["op"] as? JsonObject
            PostSummary(
                id = topic.long("postId") ?: return@mapNotNull null,
                title = topic.str("titleText")?.trim() ?: return@mapNotNull null,
                authorName = op?.str("name"),
                authorUid = op?.long("uid"),
                views = topic.str("views")?.toIntOrNull() ?: topic.int("views"),
                comments = topic.int("comments"),
                lastActive = topic.time("lastCommentDate"),
                categoryName = topic.str("categoryWord"),
                pinned = topic.bool("pined") ?: false,
                award = topic.bool("award") ?: false,
                locked = topic.bool("locked") ?: false,
                readLimit = ReadLimit.of(topic.int("rank") ?: 0),
            )
        }
}
