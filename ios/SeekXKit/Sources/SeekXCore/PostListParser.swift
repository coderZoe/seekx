import Foundation

/// 解析帖子列表 HTML，首页、分区、搜索是同一种结构
enum PostListParser {
    /// 第 page 页，网页显示着的翻页栏里有"下一页"时才有下一页；网页搜不到时把翻页栏藏起来，里面照样有"下一页"
    static func parse(_ html: String, page: Int) -> PostListPage {
        guard let doc = Html.parse(html) else { return PostListPage(items: [], next: nil, rotating: []) }
        let hasNext = doc.all(".nsk-pager").contains { shown($0) && $0.first("a[rel=next]") != nil }
        return PostListPage(
            items: doc.all("ul.post-list > li.post-list-item").compactMap(parseItem),
            next: hasNext ? page + 1 : nil,
            rotating: PageConfig.read(html).map(rotating) ?? []
        )
    }

    /// 网页没把它藏起来（网页用 display:none 藏）
    private static func shown(_ element: HtmlElement) -> Bool {
        !element.attribute("style").replacingOccurrences(of: " ", with: "").contains("display:none")
    }

    /// 列表里的一条，连同标题后面的置顶、精品、只读、阅读等级标记
    private static func parseItem(_ item: HtmlElement) -> PostSummary? {
        guard let link = item.first(".post-title a[href]"), let id = Posts.link(link.attribute("href"))?.postId else { return nil }
        let author = item.first(".info-author a")
        let title = item.first(".post-title")
        return PostSummary(
            id: id,
            title: link.plainText.trimmed,
            authorName: author?.plainText.trimmed.nonEmpty,
            authorUid: (item.first("img[data-uid]")?.attribute("data-uid")).flatMap { Int($0) }
                ?? author.flatMap { Members.spaceLink($0.attribute("href")) },
            views: (item.first(".info-views span")?.plainText.trimmed).flatMap { Int($0) },
            comments: (item.first(".info-comments-count span")?.plainText.trimmed).flatMap { Int($0) },
            lastActive: item.first(".info-last-comment-time time[datetime]").flatMap { parseSiteDate($0.attribute("datetime")) },
            categoryName: item.first(".post-info a[href^=/categories/]")?.plainText.trimmed,
            pinned: title?.first(".pined, [title=置顶]") != nil,
            award: title?.first("a[href=\"/award\"]") != nil,
            locked: title?.first(".nsk-badge.read-only") != nil,
            readLimit: (title?.first("use[href=\"#lock\"]")?.closest("span")?.plainText.trimmed).flatMap { Int($0) }.flatMap(ReadLimit.of)
        )
    }

    /// 页面内嵌数据里的轮播置顶帖，网页把它们放在列表上面轮流显示
    private static func rotating(_ config: JSONObject) -> [PostSummary] {
        (config.array("rotateTopics") ?? []).compactMap { item in
            guard let topic = (item as? [String: Any]).map(JSONObject.init),
                  let id = topic.int("postId"),
                  let title = topic.string("titleText")?.trimmed else { return nil }
            let op = topic.object("op")
            return PostSummary(
                id: id,
                title: title,
                authorName: op?.string("name"),
                authorUid: op?.int("uid"),
                views: topic.string("views").flatMap { Int($0) } ?? topic.int("views"),
                comments: topic.int("comments"),
                lastActive: topic.date("lastCommentDate"),
                categoryName: topic.string("categoryWord"),
                pinned: topic.bool("pined") ?? false,
                award: topic.bool("award") ?? false,
                locked: topic.bool("locked") ?? false,
                readLimit: ReadLimit.of(topic.int("rank") ?? 0)
            )
        }
    }
}
